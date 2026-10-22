#include "online_subtitle_contract.h"

#include <QJsonArray>
#include <QRegularExpression>
#include <QUrl>
#include <QVariant>

namespace seal {

namespace {

QString textOf(const QJsonValue& value) {
    if (value.isString()) return value.toString();
    if (value.isDouble()) return QString::number(value.toDouble(), 'f', 0);
    return {};
}

} // namespace

QString openSubtitlesLanguageCode(int language) {
    switch (static_cast<OnlineSubtitleLanguage>(language)) {
    case OnlineSubtitleLanguage::SimplifiedChinese:
        return QStringLiteral("zh-CN");
    case OnlineSubtitleLanguage::TraditionalChinese:
        return QStringLiteral("zh-TW");
    case OnlineSubtitleLanguage::Japanese:
        return QStringLiteral("ja");
    case OnlineSubtitleLanguage::Korean:
        return QStringLiteral("ko");
    case OnlineSubtitleLanguage::English:
        break;
    }
    return QStringLiteral("en");
}

QVariantMap OnlineSubtitleResult::toVariant() const {
    QVariantList fileList;
    for (const OnlineSubtitleFile& file : files) {
        fileList.push_back(QVariantMap{
            {QStringLiteral("id"), file.id},
            {QStringLiteral("fileName"), file.fileName},
            {QStringLiteral("url"), file.url},
        });
    }
    return QVariantMap{
        {QStringLiteral("provider"), provider},
        {QStringLiteral("id"), id},
        {QStringLiteral("title"), title},
        {QStringLiteral("comments"), comments},
        {QStringLiteral("subtitleFormat"), subtitleFormat},
        {QStringLiteral("language"), language},
        {QStringLiteral("downloadCount"), downloadCount},
        {QStringLiteral("imageUrl"), imageUrl},
        {QStringLiteral("files"), fileList},
    };
}

OnlineSubtitleResult OnlineSubtitleResult::fromVariant(const QVariantMap& map) {
    OnlineSubtitleResult result;
    result.provider = map.value(QStringLiteral("provider")).toInt();
    result.id = map.value(QStringLiteral("id")).toString();
    result.title = map.value(QStringLiteral("title")).toString();
    result.comments = map.value(QStringLiteral("comments")).toString();
    result.subtitleFormat = map.value(QStringLiteral("subtitleFormat")).toString();
    result.language = map.value(QStringLiteral("language")).toString();
    result.downloadCount = map.value(QStringLiteral("downloadCount")).toInt();
    result.imageUrl = map.value(QStringLiteral("imageUrl")).toString();
    const QVariantList files = map.value(QStringLiteral("files")).toList();
    for (const QVariant& v : files) {
        const QVariantMap f = v.toMap();
        result.files.push_back(OnlineSubtitleFile{
            f.value(QStringLiteral("id")).toString(),
            f.value(QStringLiteral("fileName")).toString(),
            f.value(QStringLiteral("url")).toString(),
        });
    }
    return result;
}

OnlineSubtitleSearchPage parseOpenSubtitlesSearch(const QJsonObject& body) {
    OnlineSubtitleSearchPage page;
    if (!body.value(QStringLiteral("data")).isArray()) {
        page.error = body.value(QStringLiteral("message")).toString();
        if (page.error.isEmpty()) {
            page.error = QStringLiteral("Failed to parse OpenSubtitlesSearchData");
        }
        return page;
    }
    const QJsonArray data = body.value(QStringLiteral("data")).toArray();
    for (const QJsonValue& v : data) {
        const QJsonObject entry = v.toObject();
        const QJsonObject attributes =
            entry.value(QStringLiteral("attributes")).toObject();
        const QJsonObject feature =
            attributes.value(QStringLiteral("feature_details")).toObject();
        OnlineSubtitleResult result;
        result.provider = static_cast<int>(OnlineSubtitleProvider::OpenSubtitles);
        result.id = textOf(entry.value(QStringLiteral("id")));
        result.title = attributes.value(QStringLiteral("release")).toString();
        if (result.title.isEmpty()) {
            result.title = feature.value(QStringLiteral("title")).toString();
        }
        result.comments = attributes.value(QStringLiteral("comments")).toString();
        result.subtitleFormat = attributes.value(QStringLiteral("format")).toString();
        result.language = attributes.value(QStringLiteral("language")).toString();
        result.downloadCount =
            attributes.value(QStringLiteral("download_count")).toInt();
        const QJsonArray links =
            attributes.value(QStringLiteral("related_links")).toArray();
        for (const QJsonValue& link : links) {
            const QString img =
                link.toObject().value(QStringLiteral("img_url")).toString();
            if (!img.isEmpty()) {
                result.imageUrl = img;
                break;
            }
        }
        const QJsonArray files = attributes.value(QStringLiteral("files")).toArray();
        for (const QJsonValue& fileValue : files) {
            const QJsonObject file = fileValue.toObject();
            const QString fileId = textOf(file.value(QStringLiteral("file_id")));
            if (fileId.isEmpty()) continue;
            result.files.push_back(OnlineSubtitleFile{
                fileId, file.value(QStringLiteral("file_name")).toString(), {}});
        }
        if (result.files.isEmpty()) continue; // nothing downloadable
        page.results.push_back(result);
    }
    const int current = body.value(QStringLiteral("page")).toInt(1);
    const int total = body.value(QStringLiteral("total_pages")).toInt(1);
    page.hasMore = current < total;
    return page;
}

OnlineSubtitleDownloadLink parseOpenSubtitlesDownload(const QJsonObject& body) {
    OnlineSubtitleDownloadLink link;
    link.link = body.value(QStringLiteral("link")).toString();
    link.fileName = body.value(QStringLiteral("file_name")).toString();
    if (link.link.isEmpty()) {
        link.error = body.value(QStringLiteral("message")).toString();
        if (link.error.isEmpty()) {
            link.error =
                QStringLiteral("Failed to parse OpenSubtitlesDownloadLinkData");
        }
    }
    return link;
}

QString assrtErrorMessage(int status, const QString& serverMessage) {
    switch (status) {
    case 101:
        return QStringLiteral("keyword must be longer than 3 characters");
    case 20001:
        return QStringLiteral("invalid ASSRT token");
    case 20900:
        return QStringLiteral("subtitle not found");
    case 30900:
        return QStringLiteral("ASSRT request quota exceeded");
    default:
        break;
    }
    return serverMessage.isEmpty()
               ? QStringLiteral("ASSRT API error: %1").arg(status)
               : QStringLiteral("ASSRT API error: %1").arg(serverMessage);
}

namespace {

/// Common `subs[]` fields shared by search and detail rows.
OnlineSubtitleResult assrtRow(const QJsonObject& sub) {
    OnlineSubtitleResult result;
    result.provider = static_cast<int>(OnlineSubtitleProvider::Assrt);
    result.id = textOf(sub.value(QStringLiteral("id")));
    result.title = sub.value(QStringLiteral("native_name")).toString();
    if (result.title.isEmpty()) {
        result.title = sub.value(QStringLiteral("title")).toString();
    }
    result.comments = sub.value(QStringLiteral("videoname")).toString();
    result.subtitleFormat = sub.value(QStringLiteral("subtype")).toString();
    result.language = sub.value(QStringLiteral("lang"))
                          .toObject()
                          .value(QStringLiteral("desc"))
                          .toString()
                          .simplified();
    result.downloadCount = sub.value(QStringLiteral("down_count")).toInt();
    return result;
}

bool assrtFailed(const QJsonObject& body, QString* error) {
    const int status = body.value(QStringLiteral("status")).toInt(-1);
    if (status == 0) return false;
    *error = assrtErrorMessage(
        status, body.value(QStringLiteral("errmsg")).toString());
    return true;
}

} // namespace

OnlineSubtitleSearchPage parseAssrtSearch(const QJsonObject& body,
                                          int requested) {
    OnlineSubtitleSearchPage page;
    if (assrtFailed(body, &page.error)) return page;
    const QJsonArray subs = body.value(QStringLiteral("sub"))
                                .toObject()
                                .value(QStringLiteral("subs"))
                                .toArray();
    for (const QJsonValue& v : subs) {
        const OnlineSubtitleResult row = assrtRow(v.toObject());
        if (row.id.isEmpty()) continue;
        page.results.push_back(row);
    }
    page.hasMore = requested > 0 && subs.size() >= requested;
    return page;
}

OnlineSubtitleResult parseAssrtDetail(const QJsonObject& body,
                                      const OnlineSubtitleResult& base,
                                      QString* error) {
    error->clear();
    if (assrtFailed(body, error)) return base;
    const QJsonArray subs = body.value(QStringLiteral("sub"))
                                .toObject()
                                .value(QStringLiteral("subs"))
                                .toArray();
    if (subs.isEmpty()) {
        *error = QStringLiteral("ASSRT detail has no subtitle data");
        return base;
    }
    const QJsonObject sub = subs.first().toObject();
    OnlineSubtitleResult result = assrtRow(sub);
    if (result.title.isEmpty()) result.title = base.title;
    if (result.comments.isEmpty()) result.comments = base.comments;
    if (result.language.isEmpty()) result.language = base.language;
    if (result.subtitleFormat.isEmpty()) result.subtitleFormat = base.subtitleFormat;
    result.imageUrl = base.imageUrl;

    const QJsonArray fileList = sub.value(QStringLiteral("filelist")).toArray();
    int index = 0;
    for (const QJsonValue& v : fileList) {
        const QJsonObject file = v.toObject();
        const QString url = file.value(QStringLiteral("url")).toString();
        if (url.isEmpty()) continue;
        result.files.push_back(OnlineSubtitleFile{
            QString::number(index++), file.value(QStringLiteral("f")).toString(),
            url});
    }
    if (result.files.isEmpty()) {
        // Single file (or an archive we cannot open): the top-level url.
        const QString url = sub.value(QStringLiteral("url")).toString();
        const QString name = sub.value(QStringLiteral("filename")).toString();
        if (!url.isEmpty()) {
            result.files.push_back(OnlineSubtitleFile{QStringLiteral("0"), name, url});
        }
    }
    if (result.files.isEmpty()) {
        *error = QStringLiteral("ASSRT detail has no subtitle data");
    }
    return result;
}

QString subtitleSearchKeyword(const QJsonObject& item) {
    const QString name = item.value(QStringLiteral("Name")).toString().trimmed();
    if (item.value(QStringLiteral("Type")).toString() != QLatin1String("Episode")) {
        return name;
    }
    const QString series =
        item.value(QStringLiteral("SeriesName")).toString().trimmed();
    const int season = item.value(QStringLiteral("ParentIndexNumber")).toInt(-1);
    const int episode = item.value(QStringLiteral("IndexNumber")).toInt(-1);
    QString keyword = series.isEmpty() ? name : series;
    if (season >= 0 && episode >= 0) {
        keyword += QStringLiteral(" S%1E%2")
                       .arg(season, 2, 10, QLatin1Char('0'))
                       .arg(episode, 2, 10, QLatin1Char('0'));
    }
    return keyword.trimmed();
}

bool isArchiveFileName(const QString& name) {
    const QString lower = name.toLower();
    return lower.endsWith(QLatin1String(".rar")) ||
           lower.endsWith(QLatin1String(".zip")) ||
           lower.endsWith(QLatin1String(".7z"));
}

QString subtitleLocalFileName(const QString& name, const QString& fallback) {
    QString base = name;
    const int query = base.indexOf(QLatin1Char('?'));
    if (query >= 0) base.truncate(query);
    base = QUrl::fromPercentEncoding(base.toUtf8());
    const int slash = base.lastIndexOf(QRegularExpression(QStringLiteral("[/\\\\]")));
    if (slash >= 0) base = base.mid(slash + 1);
    static const QRegularExpression illegal(QStringLiteral("[<>:\"|?*\\x00-\\x1f]"));
    base.replace(illegal, QStringLiteral("_"));
    base = base.trimmed();
    return base.isEmpty() ? fallback : base;
}

} // namespace seal
