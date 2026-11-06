#include "danmaku_contract.h"

#include <algorithm>
#include <QCryptographicHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QXmlStreamReader>
#include <QXmlStreamWriter>

namespace seal {

namespace {

QJsonObject jsonObject(const QByteArray& body, QString* error) {
    QJsonParseError parseError{};
    const QJsonDocument doc = QJsonDocument::fromJson(body, &parseError);
    if (parseError.error != QJsonParseError::NoError) {
        if (error) *error = parseError.errorString();
        return {};
    }
    if (!doc.isObject()) {
        if (error) *error = QStringLiteral("响应不是 JSON 对象");
        return {};
    }
    return doc.object();
}

/// The dandanplay API reports failures with `success: false` plus an
/// `errorMessage`; surface that instead of a generic failure.
QString apiError(const QJsonObject& root) {
    if (root.value(QStringLiteral("success")).toBool(true)) return {};
    const QString message = root.value(QStringLiteral("errorMessage")).toString();
    if (!message.isEmpty()) return message;
    return QStringLiteral("接口返回失败 (errorCode %1)")
        .arg(root.value(QStringLiteral("errorCode")).toInt());
}

int colorFromInt(int value) {
    if (value < 0) return 0xFFFFFF;
    // dandanplay uses R * 65536 + G * 256 + B.
    const int r = (value >> 16) & 0xFF;
    const int g = (value >> 8) & 0xFF;
    const int b = value & 0xFF;
    return (r << 16) | (g << 8) | b;
}

} // namespace

// --- settings ------------------------------------------------------------

QVariantMap DanmakuSettings::toMap() const {
    return QVariantMap{
        {QStringLiteral("enabled"), enabled},
        {QStringLiteral("opacity"), opacity},
        {QStringLiteral("scale"), scale},
        {QStringLiteral("scrollSpeed"), scrollSpeed},
        {QStringLiteral("maxScrollLines"), maxScrollLines},
        {QStringLiteral("maxTopLines"), maxTopLines},
        {QStringLiteral("maxBottomLines"), maxBottomLines},
        {QStringLiteral("maxOnScreen"), maxOnScreen},
        {QStringLiteral("syncOffsetMs"), syncOffsetMs},
        {QStringLiteral("bold"), bold},
        {QStringLiteral("mergeDuplicates"), mergeDuplicates},
        {QStringLiteral("chConvert"), chConvert},
        {QStringLiteral("apiUrl"), apiUrl},
        {QStringLiteral("appId"), appId},
        {QStringLiteral("appSecret"), appSecret},
    };
}

DanmakuSettings DanmakuSettings::fromMap(const QVariantMap& map) {
    DanmakuSettings settings;
    settings.enabled = map.value(QStringLiteral("enabled"), settings.enabled).toBool();
    settings.opacity = map.value(QStringLiteral("opacity"), settings.opacity).toDouble();
    settings.scale = map.value(QStringLiteral("scale"), settings.scale).toDouble();
    settings.scrollSpeed =
        map.value(QStringLiteral("scrollSpeed"), settings.scrollSpeed).toDouble();
    settings.maxScrollLines =
        map.value(QStringLiteral("maxScrollLines"), settings.maxScrollLines).toInt();
    settings.maxTopLines =
        map.value(QStringLiteral("maxTopLines"), settings.maxTopLines).toInt();
    settings.maxBottomLines =
        map.value(QStringLiteral("maxBottomLines"), settings.maxBottomLines).toInt();
    settings.maxOnScreen =
        map.value(QStringLiteral("maxOnScreen"), settings.maxOnScreen).toInt();
    settings.syncOffsetMs =
        map.value(QStringLiteral("syncOffsetMs"), settings.syncOffsetMs).toInt();
    settings.bold = map.value(QStringLiteral("bold"), settings.bold).toBool();
    settings.mergeDuplicates =
        map.value(QStringLiteral("mergeDuplicates"), settings.mergeDuplicates).toBool();
    settings.chConvert = map.value(QStringLiteral("chConvert"), settings.chConvert).toInt();
    settings.apiUrl = map.value(QStringLiteral("apiUrl"), settings.apiUrl).toString();
    settings.appId = map.value(QStringLiteral("appId"), settings.appId).toString();
    settings.appSecret =
        map.value(QStringLiteral("appSecret"), settings.appSecret).toString();
    settings.clamp();
    return settings;
}

void DanmakuSettings::clamp() {
    opacity = qBound(0.0, opacity, 1.0);
    scale = qBound(0.1, scale, 3.0);
    scrollSpeed = qBound(0.1, scrollSpeed, 3.0);
    maxScrollLines = qBound(0, maxScrollLines, 20);
    maxTopLines = qBound(0, maxTopLines, 20);
    maxBottomLines = qBound(0, maxBottomLines, 20);
    maxOnScreen = qBound(1, maxOnScreen, 500);
    syncOffsetMs = qBound(-36000, syncOffsetMs, 36000);
    chConvert = qBound(0, chConvert, 2);
    apiUrl = apiUrl.trimmed();
    if (apiUrl.isEmpty()) apiUrl = QStringLiteral("https://api.dandanplay.net");
    while (apiUrl.endsWith(QLatin1Char('/'))) apiUrl.chop(1);
    appId = appId.trimmed();
    appSecret = appSecret.trimmed();
}

// --- XML -----------------------------------------------------------------

QVector<DanmakuComment> parseDanmakuXml(const QByteArray& xml, QString* error) {
    QVector<DanmakuComment> comments;
    QXmlStreamReader reader(xml);
    qint64 nextId = 1;
    while (!reader.atEnd()) {
        reader.readNext();
        if (!reader.isStartElement()) continue;
        if (reader.name() != QLatin1String("d")) continue;
        // p = "time,mode,size,color" in the XML format.
        const QStringList parts =
            reader.attributes().value(QLatin1String("p")).toString().split(QLatin1Char(','));
        DanmakuComment comment;
        comment.id = nextId++;
        if (!parts.isEmpty()) {
            bool ok = false;
            comment.time = parts.at(0).toDouble(&ok);
            if (!ok) comment.time = 0.0;
        }
        if (parts.size() > 1) comment.mode = parts.at(1).toInt();
        if (parts.size() > 2) {
            const int size = parts.at(2).toInt();
            if (size > 0) comment.size = size;
        }
        if (parts.size() > 3) comment.color = colorFromInt(parts.at(3).toInt());
        QString text = reader.attributes().value(QLatin1String("m")).toString();
        if (text.isEmpty()) text = reader.readElementText();
        comment.text = text;
        if (!comment.text.isEmpty()) comments.append(comment);
    }
    if (reader.hasError()) {
        if (error) *error = reader.errorString();
        return {};
    }
    if (error) error->clear();
    // DanmakuOverlay.advance() walks the list assuming ascending time (it
    // breaks on the first `due > pos`), so local XML must be time-ordered.
    // Stable sort keeps the original relative order of comments that share
    // the same timestamp (matching parseDandanplayComments' ordering).
    std::stable_sort(comments.begin(), comments.end(),
                     [](const DanmakuComment& a, const DanmakuComment& b) {
                         return a.time < b.time;
                     });
    return comments;
}

QByteArray buildDanmakuXml(const QVector<DanmakuComment>& comments) {
    QByteArray out;
    QXmlStreamWriter writer(&out);
    writer.setAutoFormatting(true);
    writer.setAutoFormattingIndent(1);
    writer.writeStartDocument();
    writer.writeStartElement(QStringLiteral("i"));
    writer.writeTextElement(QStringLiteral("chatserver"),
                            QStringLiteral("chat.dandanplay.net"));
    writer.writeTextElement(QStringLiteral("chatid"), QStringLiteral("0"));
    writer.writeTextElement(QStringLiteral("source"), QStringLiteral("sealPlayer"));
    for (const DanmakuComment& comment : comments) {
        writer.writeStartElement(QStringLiteral("d"));
        writer.writeAttribute(QStringLiteral("p"),
                              QStringLiteral("%1,%2,%3,%4")
                                  .arg(comment.time, 0, 'f', 2)
                                  .arg(comment.mode)
                                  .arg(comment.size)
                                  .arg(comment.color & 0xFFFFFF));
        writer.writeAttribute(QStringLiteral("m"), comment.text);
        writer.writeCharacters(comment.text);
        writer.writeEndElement();
    }
    writer.writeEndElement();
    writer.writeEndDocument();
    return out;
}

QVector<DanmakuComment> mergeDuplicateComments(
    const QVector<DanmakuComment>& comments) {
    QVector<DanmakuComment> merged;
    merged.reserve(comments.size());
    for (const DanmakuComment& comment : comments) {
        bool mergedIntoPrevious = false;
        // Only merge with the previous entry: comments arrive sorted by time.
        for (int i = merged.size() - 1; i >= 0; --i) {
            if (comment.time - merged.at(i).time > 0.5) break;
            if (merged.at(i).text == comment.text &&
                merged.at(i).mode == comment.mode) {
                merged[i].count += comment.count;
                mergedIntoPrevious = true;
                break;
            }
        }
        if (!mergedIntoPrevious) merged.append(comment);
    }
    return merged;
}

// --- dandanplay responses -------------------------------------------------

QVector<DanmakuComment> parseDandanplayComments(const QByteArray& body,
                                                QString* error) {
    const QJsonObject root = jsonObject(body, error);
    if (error && !error->isEmpty()) return {};
    const QString failure = apiError(root);
    if (!failure.isEmpty()) {
        if (error) *error = failure;
        return {};
    }
    QVector<DanmakuComment> comments;
    const QJsonArray array = root.value(QStringLiteral("comments")).toArray();
    comments.reserve(array.size());
    for (const QJsonValue& value : array) {
        const QJsonObject object = value.toObject();
        DanmakuComment comment;
        comment.id = static_cast<qint64>(object.value(QStringLiteral("cid")).toDouble());
        comment.text = object.value(QStringLiteral("m")).toString();
        // p = "time,mode,color,userId" in the API response.
        const QStringList parts =
            object.value(QStringLiteral("p")).toString().split(QLatin1Char(','));
        if (parts.isEmpty()) continue;
        bool ok = false;
        comment.time = parts.at(0).toDouble(&ok);
        if (!ok) continue;
        if (parts.size() > 1) comment.mode = parts.at(1).toInt();
        if (parts.size() > 2) comment.color = colorFromInt(parts.at(2).toInt());
        if (comment.text.isEmpty()) continue;
        comments.append(comment);
    }
    std::sort(comments.begin(), comments.end(),
              [](const DanmakuComment& a, const DanmakuComment& b) {
                  return a.time < b.time;
              });
    if (error) error->clear();
    return comments;
}

QList<DanmakuAnime> parseDandanplaySearch(const QByteArray& body, QString* error) {
    const QJsonObject root = jsonObject(body, error);
    if (error && !error->isEmpty()) return {};
    const QString failure = apiError(root);
    if (!failure.isEmpty()) {
        if (error) *error = failure;
        return {};
    }
    QList<DanmakuAnime> animes;
    const QJsonArray array = root.value(QStringLiteral("animes")).toArray();
    for (const QJsonValue& value : array) {
        const QJsonObject object = value.toObject();
        DanmakuAnime anime;
        anime.animeId = object.value(QStringLiteral("animeId")).toInt();
        anime.animeTitle = object.value(QStringLiteral("animeTitle")).toString();
        anime.typeDescription =
            object.value(QStringLiteral("typeDescription")).toString();
        anime.episodeCount = object.value(QStringLiteral("episodeCount")).toInt();
        anime.imageUrl = object.value(QStringLiteral("imageUrl")).toString();
        const QJsonObject danmuUrl =
            object.value(QStringLiteral("danmuUrl")).toObject();
        anime.danmuName = danmuUrl.value(QStringLiteral("name")).toString();
        anime.danmuUrl = danmuUrl.value(QStringLiteral("url")).toString();
        if (anime.animeTitle.isEmpty()) continue;
        animes.append(anime);
    }
    if (error) error->clear();
    return animes;
}

QList<DanmakuEpisode> parseDandanplayBangumi(const QByteArray& body,
                                              QString* error) {
    const QJsonObject root = jsonObject(body, error);
    if (error && !error->isEmpty()) return {};
    const QString failure = apiError(root);
    if (!failure.isEmpty()) {
        if (error) *error = failure;
        return {};
    }
    const QJsonObject bangumi = root.value(QStringLiteral("bangumi")).toObject();
    QList<DanmakuEpisode> episodes;
    const QJsonArray array = bangumi.value(QStringLiteral("episodes")).toArray();
    for (const QJsonValue& value : array) {
        const QJsonObject object = value.toObject();
        DanmakuEpisode episode;
        episode.episodeId =
            static_cast<qint64>(object.value(QStringLiteral("episodeId")).toDouble());
        episode.episodeTitle =
            object.value(QStringLiteral("episodeTitle")).toString();
        episode.episodeNumber =
            object.value(QStringLiteral("episodeNumber")).toString();
        if (episode.episodeId <= 0) continue;
        episodes.append(episode);
    }
    if (error) error->clear();
    return episodes;
}

QList<DanmakuMatch> parseDandanplayMatch(const QByteArray& body, QString* error) {
    const QJsonObject root = jsonObject(body, error);
    if (error && !error->isEmpty()) return {};
    const QString failure = apiError(root);
    if (!failure.isEmpty()) {
        if (error) *error = failure;
        return {};
    }
    QList<DanmakuMatch> matches;
    const QJsonArray array = root.value(QStringLiteral("matches")).toArray();
    for (const QJsonValue& value : array) {
        const QJsonObject object = value.toObject();
        DanmakuMatch match;
        match.animeId = object.value(QStringLiteral("animeId")).toInt();
        match.animeTitle = object.value(QStringLiteral("animeTitle")).toString();
        match.episodeId =
            static_cast<qint64>(object.value(QStringLiteral("episodeId")).toDouble());
        match.episodeTitle = object.value(QStringLiteral("episodeTitle")).toString();
        match.shift = object.value(QStringLiteral("shift")).toDouble();
        match.typeDescription =
            object.value(QStringLiteral("typeDescription")).toString();
        if (match.episodeId <= 0) continue;
        matches.append(match);
    }
    if (error) error->clear();
    return matches;
}

// --- helpers --------------------------------------------------------------

QString dandanplaySignature(const QString& appId, qint64 timestamp,
                             const QString& path, const QString& appSecret) {
    const QByteArray payload =
        appId.toUtf8() + QByteArray::number(timestamp) + path.toUtf8() +
        appSecret.toUtf8();
    return QString::fromLatin1(
        QCryptographicHash::hash(payload, QCryptographicHash::Sha256).toBase64());
}

QString sanitizeDanmakuFileName(const QString& title) {
    static const QRegularExpression invalid(QStringLiteral("[\\\\/:*?\"<>|]"));
    static const QRegularExpression spaces(QStringLiteral("\\s+"));
    static const QRegularExpression underscoreSpace(QStringLiteral("_ "));
    QString cleaned = title;
    cleaned.replace(invalid, QStringLiteral("_"));
    cleaned.replace(spaces, QStringLiteral(" "));
    cleaned.replace(underscoreSpace, QStringLiteral("_"));
    cleaned = cleaned.trimmed();
    if (cleaned.isEmpty()) cleaned = QStringLiteral("danmaku");
    if (cleaned.length() > 60) cleaned = cleaned.left(60);
    return cleaned;
}

QString danmakuExportFileName(const QString& title, const QDateTime& when) {
    return QStringLiteral("Hills_Danmaku_%1_%2.xml")
        .arg(sanitizeDanmakuFileName(title),
             when.toString(QStringLiteral("yyyyMMdd-HHmmss")));
}

QString danmakuSearchKeyword(const QJsonObject& item) {
    const QString series =
        item.value(QStringLiteral("SeriesName")).toString().trimmed();
    if (!series.isEmpty()) return series;
    return item.value(QStringLiteral("Name")).toString().trimmed();
}

QString danmakuFileName(const QJsonObject& item) {
    QString path = item.value(QStringLiteral("Path")).toString().trimmed();
    if (path.isEmpty()) {
        const QJsonArray sources =
            item.value(QStringLiteral("MediaSources")).toArray();
        for (const QJsonValue& value : sources) {
            path = value.toObject().value(QStringLiteral("Path")).toString().trimmed();
            if (!path.isEmpty()) break;
        }
    }
    if (!path.isEmpty()) {
        const int slash = path.lastIndexOf(QRegularExpression(QStringLiteral("[/\\\\]")));
        if (slash >= 0) path = path.mid(slash + 1);
        return path;
    }
    // Fall back to the item name (the file extension is not needed for the
    // dandanplay file name match).
    return item.value(QStringLiteral("Name")).toString().trimmed();
}

} // namespace seal
