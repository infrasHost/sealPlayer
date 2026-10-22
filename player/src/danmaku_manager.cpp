#include "danmaku_manager.h"

#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QSslConfiguration>
#include <QUrlQuery>

namespace seal {

namespace {

QString baseUrlWithoutTrailingSlash(const QString& url) {
    QString base = url.trimmed();
    while (base.endsWith(QLatin1Char('/'))) base.chop(1);
    return base;
}

} // namespace

DanmakuManager::DanmakuManager(Config config, QObject* parent)
    : QObject(parent), m_config(std::move(config)) {
    if (!m_config.httpProxy.isEmpty()) {
        const QUrl proxyUrl(m_config.httpProxy);
        if (proxyUrl.isValid() && !proxyUrl.host().isEmpty()) {
            m_nam.setProxy(QNetworkProxy(
                QNetworkProxy::HttpProxy, proxyUrl.host(),
                static_cast<quint16>(proxyUrl.port(8080)), proxyUrl.userName(),
                proxyUrl.password()));
        }
    }
    loadSettings();
    setSearchState(QVariantMap{{QStringLiteral("status"), StatusIdle},
                                {QStringLiteral("results"), QVariantList()},
                                {QStringLiteral("errorMessage"), QString()}});
    setDetailsState(QVariantMap{{QStringLiteral("status"), StatusIdle},
                                 {QStringLiteral("episodes"), QVariantList()},
                                 {QStringLiteral("errorMessage"), QString()}});
    setMatchState(QVariantMap{{QStringLiteral("status"), StatusIdle},
                               {QStringLiteral("matches"), QVariantList()},
                               {QStringLiteral("errorMessage"), QString()}});
}

// --- settings ------------------------------------------------------------

void DanmakuManager::loadSettings() {
    if (m_config.settingsPath.isEmpty()) return;
    QSettings settings(m_config.settingsPath, QSettings::IniFormat);
    settings.beginGroup(QStringLiteral("danmaku"));
    DanmakuSettings loaded;
    loaded.enabled = settings.value(QStringLiteral("enabled"), loaded.enabled).toBool();
    loaded.opacity = settings.value(QStringLiteral("opacity"), loaded.opacity).toDouble();
    loaded.scale = settings.value(QStringLiteral("scale"), loaded.scale).toDouble();
    loaded.scrollSpeed =
        settings.value(QStringLiteral("scrollSpeed"), loaded.scrollSpeed).toDouble();
    loaded.maxScrollLines =
        settings.value(QStringLiteral("maxScrollLines"), loaded.maxScrollLines).toInt();
    loaded.maxTopLines =
        settings.value(QStringLiteral("maxTopLines"), loaded.maxTopLines).toInt();
    loaded.maxBottomLines =
        settings.value(QStringLiteral("maxBottomLines"), loaded.maxBottomLines).toInt();
    loaded.maxOnScreen =
        settings.value(QStringLiteral("maxOnScreen"), loaded.maxOnScreen).toInt();
    loaded.syncOffsetMs =
        settings.value(QStringLiteral("syncOffsetMs"), loaded.syncOffsetMs).toInt();
    loaded.bold = settings.value(QStringLiteral("bold"), loaded.bold).toBool();
    loaded.mergeDuplicates =
        settings.value(QStringLiteral("mergeDuplicates"), loaded.mergeDuplicates).toBool();
    loaded.chConvert = settings.value(QStringLiteral("chConvert"), loaded.chConvert).toInt();
    loaded.apiUrl = settings.value(QStringLiteral("apiUrl"), loaded.apiUrl).toString();
    loaded.appId = settings.value(QStringLiteral("appId"), loaded.appId).toString();
    loaded.appSecret =
        settings.value(QStringLiteral("appSecret"), loaded.appSecret).toString();
    m_visible = settings.value(QStringLiteral("visible"), true).toBool();
    settings.endGroup();
    loaded.clamp();
    m_settings = loaded;
}

void DanmakuManager::saveSettings() const {
    if (m_config.settingsPath.isEmpty()) return;
    QSettings settings(m_config.settingsPath, QSettings::IniFormat);
    settings.beginGroup(QStringLiteral("danmaku"));
    settings.setValue(QStringLiteral("enabled"), m_settings.enabled);
    settings.setValue(QStringLiteral("opacity"), m_settings.opacity);
    settings.setValue(QStringLiteral("scale"), m_settings.scale);
    settings.setValue(QStringLiteral("scrollSpeed"), m_settings.scrollSpeed);
    settings.setValue(QStringLiteral("maxScrollLines"), m_settings.maxScrollLines);
    settings.setValue(QStringLiteral("maxTopLines"), m_settings.maxTopLines);
    settings.setValue(QStringLiteral("maxBottomLines"), m_settings.maxBottomLines);
    settings.setValue(QStringLiteral("maxOnScreen"), m_settings.maxOnScreen);
    settings.setValue(QStringLiteral("syncOffsetMs"), m_settings.syncOffsetMs);
    settings.setValue(QStringLiteral("bold"), m_settings.bold);
    settings.setValue(QStringLiteral("mergeDuplicates"), m_settings.mergeDuplicates);
    settings.setValue(QStringLiteral("chConvert"), m_settings.chConvert);
    settings.setValue(QStringLiteral("apiUrl"), m_settings.apiUrl);
    settings.setValue(QStringLiteral("appId"), m_settings.appId);
    settings.setValue(QStringLiteral("appSecret"), m_settings.appSecret);
    settings.setValue(QStringLiteral("visible"), m_visible);
    settings.endGroup();
}

void DanmakuManager::updateSetting(const QString& key, const QVariant& value) {
    QVariantMap map = m_settings.toMap();
    if (!map.contains(key)) return;
    map.insert(key, value);
    const DanmakuSettings updated = DanmakuSettings::fromMap(map);
    const bool mergeChanged =
        updated.mergeDuplicates != m_settings.mergeDuplicates;
    m_settings = updated;
    saveSettings();
    if (mergeChanged) publishComments();
    emit settingsChanged();
}

void DanmakuManager::toggleVisible() { setVisible(!m_visible); }

void DanmakuManager::setVisible(bool visible) {
    if (m_visible == visible) return;
    m_visible = visible;
    saveSettings();
    emit settingsChanged();
}

void DanmakuManager::setCurrentTitle(const QString& title) {
    if (m_currentTitle == title) return;
    m_currentTitle = title;
    emit currentTitleChanged();
}

// --- state helpers --------------------------------------------------------

void DanmakuManager::setSearchState(const QVariantMap& state) {
    m_searchState = state;
    emit searchStateChanged();
}

void DanmakuManager::setDetailsState(const QVariantMap& state) {
    m_detailsState = state;
    emit detailsStateChanged();
}

void DanmakuManager::setMatchState(const QVariantMap& state) {
    m_matchState = state;
    emit matchStateChanged();
}

void DanmakuManager::setComments(const QVector<DanmakuComment>& comments,
                                  const QString& sourceTitle) {
    m_rawComments = comments;
    m_sourceTitle = sourceTitle;
    publishComments();
}

void DanmakuManager::publishComments() {
    const QVector<DanmakuComment> effective =
        m_settings.mergeDuplicates ? mergeDuplicateComments(m_rawComments)
                                    : m_rawComments;
    QVariantList list;
    list.reserve(effective.size());
    for (const DanmakuComment& comment : effective) {
        QVariantMap row;
        row.insert(QStringLiteral("time"), comment.time);
        row.insert(QStringLiteral("text"), comment.text);
        row.insert(QStringLiteral("mode"), comment.mode);
        row.insert(QStringLiteral("color"), comment.color);
        row.insert(QStringLiteral("size"), comment.size);
        row.insert(QStringLiteral("count"), comment.count);
        list.append(row);
    }
    m_comments = list;
    emit commentsChanged();
}

void DanmakuManager::clearComments() {
    m_rawComments.clear();
    m_sourceTitle.clear();
    publishComments();
}

// --- networking -----------------------------------------------------------

QNetworkReply* DanmakuManager::sendGet(const QUrl& url) {
    QNetworkRequest request(url);
    request.setRawHeader(QByteArrayLiteral("Accept"), "application/json");
    request.setRawHeader(QByteArrayLiteral("User-Agent"),
                         m_config.userAgent.toUtf8());
    if (m_config.ignoreCertificateErrors) {
        QSslConfiguration ssl = request.sslConfiguration();
        ssl.setPeerVerifyMode(QSslSocket::VerifyNone);
        request.setSslConfiguration(ssl);
    }
    applyAuth(request, url.path());
    return m_nam.get(request);
}

QNetworkReply* DanmakuManager::sendPost(const QUrl& url, const QByteArray& body) {
    QNetworkRequest request(url);
    request.setRawHeader(QByteArrayLiteral("Accept"), "application/json");
    request.setRawHeader(QByteArrayLiteral("Content-Type"), "application/json");
    request.setRawHeader(QByteArrayLiteral("User-Agent"),
                         m_config.userAgent.toUtf8());
    if (m_config.ignoreCertificateErrors) {
        QSslConfiguration ssl = request.sslConfiguration();
        ssl.setPeerVerifyMode(QSslSocket::VerifyNone);
        request.setSslConfiguration(ssl);
    }
    applyAuth(request, url.path());
    return m_nam.post(request, body);
}

void DanmakuManager::applyAuth(QNetworkRequest& request,
                                const QString& path) const {
    if (m_settings.appId.isEmpty()) return;
    const qint64 timestamp =
        QDateTime::currentSecsSinceEpoch();
    request.setRawHeader(QByteArrayLiteral("X-AppId"),
                         m_settings.appId.toUtf8());
    request.setRawHeader(QByteArrayLiteral("X-Timestamp"),
                         QByteArray::number(timestamp));
    request.setRawHeader(
        QByteArrayLiteral("X-Signature"),
        dandanplaySignature(m_settings.appId, timestamp, path,
                             m_settings.appSecret)
            .toLatin1());
}

QString DanmakuManager::apiErrorMessage(QNetworkReply* reply) const {
    const int status =
        reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QString header =
        QString::fromUtf8(reply->rawHeader("X-Error-Message")).trimmed();
    if (status == 403 && header.contains(QStringLiteral("Authentication"),
                                          Qt::CaseInsensitive)) {
        return QStringLiteral(
            "弹幕接口缺少鉴权头，请在弹幕设置中填写 AppId 与 AppSecret");
    }
    if (!header.isEmpty()) return header;
    if (status > 0) return QStringLiteral("HTTP %1").arg(status);
    return reply->errorString();
}

QUrl DanmakuManager::searchUrl(const QString& keyword) const {
    QUrl url(baseUrlWithoutTrailingSlash(m_settings.apiUrl) +
             QStringLiteral("/api/v2/search/anime"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("keyword"), keyword);
    url.setQuery(query);
    return url;
}

QUrl DanmakuManager::commentUrl(qint64 episodeId) const {
    QUrl url(baseUrlWithoutTrailingSlash(m_settings.apiUrl) +
             QStringLiteral("/api/v2/comment/%1").arg(episodeId));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("withRelated"), QStringLiteral("true"));
    query.addQueryItem(QStringLiteral("chConvert"),
                       QString::number(m_settings.chConvert));
    url.setQuery(query);
    return url;
}

QString DanmakuManager::suggestedExportFileName() const {
    const QString title = m_sourceTitle.isEmpty() ? m_currentTitle : m_sourceTitle;
    return danmakuExportFileName(title, QDateTime::currentDateTime());
}

// --- actions --------------------------------------------------------------

void DanmakuManager::searchAnime(const QString& keyword) {
    const QString trimmed = keyword.trimmed();
    setSearchState(QVariantMap{{QStringLiteral("status"), StatusLoading},
                                {QStringLiteral("keyword"), trimmed},
                                {QStringLiteral("results"), QVariantList()},
                                {QStringLiteral("errorMessage"), QString()}});
    if (trimmed.isEmpty()) {
        setSearchState(QVariantMap{{QStringLiteral("status"), StatusIdle},
                                    {QStringLiteral("keyword"), trimmed},
                                    {QStringLiteral("results"), QVariantList()},
                                    {QStringLiteral("errorMessage"), QString()}});
        return;
    }
    if (m_settings.appId.isEmpty()) {
        setSearchState(QVariantMap{
            {QStringLiteral("status"), StatusFailure},
            {QStringLiteral("keyword"), trimmed},
            {QStringLiteral("results"), QVariantList()},
            {QStringLiteral("errorMessage"),
             QStringLiteral("尚未配置弹幕接口凭据，请先在弹幕设置中填写 AppId")}});
        emit errorOccurred(QStringLiteral(
            "尚未配置弹幕接口凭据，请先在弹幕设置中填写 AppId 与 AppSecret"));
        return;
    }
    QNetworkReply* reply = sendGet(searchUrl(trimmed));
    connect(reply, &QNetworkReply::finished, this, [this, reply, trimmed]() {
        reply->deleteLater();
        const QByteArray body = reply->readAll();
        if (reply->error() != QNetworkReply::NoError) {
            const QString message = apiErrorMessage(reply);
            setSearchState(QVariantMap{
                {QStringLiteral("status"), StatusFailure},
                {QStringLiteral("keyword"), trimmed},
                {QStringLiteral("results"), QVariantList()},
                {QStringLiteral("errorMessage"), message}});
            emit errorOccurred(message);
            return;
        }
        QString error;
        const QList<DanmakuAnime> animes = parseDandanplaySearch(body, &error);
        if (!error.isEmpty()) {
            setSearchState(QVariantMap{
                {QStringLiteral("status"), StatusFailure},
                {QStringLiteral("keyword"), trimmed},
                {QStringLiteral("results"), QVariantList()},
                {QStringLiteral("errorMessage"), error}});
            emit errorOccurred(error);
            return;
        }
        QVariantList results;
        for (const DanmakuAnime& anime : animes) {
            results.append(QVariantMap{
                {QStringLiteral("animeId"), anime.animeId},
                {QStringLiteral("animeTitle"), anime.animeTitle},
                {QStringLiteral("typeDescription"), anime.typeDescription},
                {QStringLiteral("episodeCount"), anime.episodeCount},
                {QStringLiteral("imageUrl"), anime.imageUrl},
                {QStringLiteral("danmuName"), anime.danmuName},
                {QStringLiteral("danmuUrl"), anime.danmuUrl},
            });
        }
        setSearchState(QVariantMap{{QStringLiteral("status"), StatusSuccess},
                                    {QStringLiteral("keyword"), trimmed},
                                    {QStringLiteral("results"), results},
                                    {QStringLiteral("errorMessage"), QString()}});
    });
}

void DanmakuManager::loadAnimeDetails(int animeId) {
    setDetailsState(QVariantMap{{QStringLiteral("status"), StatusLoading},
                                 {QStringLiteral("animeId"), animeId},
                                 {QStringLiteral("animeTitle"), QString()},
                                 {QStringLiteral("episodes"), QVariantList()},
                                 {QStringLiteral("errorMessage"), QString()}});
    if (m_settings.appId.isEmpty()) {
        setDetailsState(QVariantMap{
            {QStringLiteral("status"), StatusFailure},
            {QStringLiteral("animeId"), animeId},
            {QStringLiteral("animeTitle"), QString()},
            {QStringLiteral("episodes"), QVariantList()},
            {QStringLiteral("errorMessage"),
             QStringLiteral("尚未配置弹幕接口凭据")}});
        return;
    }
    const QUrl url(baseUrlWithoutTrailingSlash(m_settings.apiUrl) +
                   QStringLiteral("/api/v2/bangumi/%1").arg(animeId));
    QNetworkReply* reply = sendGet(url);
    connect(reply, &QNetworkReply::finished, this, [this, reply, animeId]() {
        reply->deleteLater();
        const QByteArray body = reply->readAll();
        if (reply->error() != QNetworkReply::NoError) {
            const QString message = apiErrorMessage(reply);
            setDetailsState(QVariantMap{
                {QStringLiteral("status"), StatusFailure},
                {QStringLiteral("animeId"), animeId},
                {QStringLiteral("animeTitle"), QString()},
                {QStringLiteral("episodes"), QVariantList()},
                {QStringLiteral("errorMessage"), message}});
            emit errorOccurred(message);
            return;
        }
        QString error;
        const QList<DanmakuEpisode> episodes =
            parseDandanplayBangumi(body, &error);
        if (!error.isEmpty()) {
            setDetailsState(QVariantMap{
                {QStringLiteral("status"), StatusFailure},
                {QStringLiteral("animeId"), animeId},
                {QStringLiteral("animeTitle"), QString()},
                {QStringLiteral("episodes"), QVariantList()},
                {QStringLiteral("errorMessage"), error}});
            emit errorOccurred(error);
            return;
        }
        QVariantList rows;
        for (const DanmakuEpisode& episode : episodes) {
            rows.append(QVariantMap{
                {QStringLiteral("episodeId"),
                 QVariant::fromValue(static_cast<double>(episode.episodeId))},
                {QStringLiteral("episodeTitle"), episode.episodeTitle},
                {QStringLiteral("episodeNumber"), episode.episodeNumber},
            });
        }
        setDetailsState(QVariantMap{{QStringLiteral("status"), StatusSuccess},
                                    {QStringLiteral("animeId"), animeId},
                                    {QStringLiteral("animeTitle"), QString()},
                                    {QStringLiteral("episodes"), rows},
                                    {QStringLiteral("errorMessage"), QString()}});
    });
}

void DanmakuManager::loadEpisode(qint64 episodeId, const QString& animeTitle,
                                  const QString& episodeTitle) {
    if (episodeId <= 0) return;
    if (m_settings.appId.isEmpty()) {
        emit errorOccurred(QStringLiteral(
            "尚未配置弹幕接口凭据，请先在弹幕设置中填写 AppId 与 AppSecret"));
        return;
    }
    QNetworkReply* reply = sendGet(commentUrl(episodeId));
    connect(reply, &QNetworkReply::finished, this,
            [this, reply, animeTitle, episodeTitle]() {
        reply->deleteLater();
        const QByteArray body = reply->readAll();
        if (reply->error() != QNetworkReply::NoError) {
            emit errorOccurred(apiErrorMessage(reply));
            return;
        }
        QString error;
        const QVector<DanmakuComment> comments =
            parseDandanplayComments(body, &error);
        if (!error.isEmpty()) {
            emit errorOccurred(error);
            return;
        }
        QString title = animeTitle;
        if (!episodeTitle.isEmpty()) {
            title = title.isEmpty() ? episodeTitle
                                    : title + QStringLiteral(" · ") + episodeTitle;
        }
        setComments(comments, title);
        emit infoMessage(QStringLiteral("已加载 %1 条弹幕").arg(comments.size()));
    });
}

void DanmakuManager::matchFile(const QString& fileName, double durationSeconds) {
    setMatchState(QVariantMap{{QStringLiteral("status"), StatusLoading},
                               {QStringLiteral("matches"), QVariantList()},
                               {QStringLiteral("errorMessage"), QString()}});
    if (m_settings.appId.isEmpty()) {
        setMatchState(QVariantMap{
            {QStringLiteral("status"), StatusFailure},
            {QStringLiteral("matches"), QVariantList()},
            {QStringLiteral("errorMessage"),
             QStringLiteral("尚未配置弹幕接口凭据")}});
        return;
    }
    QJsonObject body;
    body.insert(QStringLiteral("fileName"), fileName);
    body.insert(QStringLiteral("matchMode"), QStringLiteral("fileNameOnly"));
    if (durationSeconds > 0) {
        body.insert(QStringLiteral("videoDuration"),
                    static_cast<int>(durationSeconds));
    }
    const QUrl url(baseUrlWithoutTrailingSlash(m_settings.apiUrl) +
                   QStringLiteral("/api/v2/match"));
    QNetworkReply* reply = sendPost(url, QJsonDocument(body).toJson(
                                          QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        const QByteArray body = reply->readAll();
        if (reply->error() != QNetworkReply::NoError) {
            const QString message = apiErrorMessage(reply);
            setMatchState(QVariantMap{
                {QStringLiteral("status"), StatusFailure},
                {QStringLiteral("matches"), QVariantList()},
                {QStringLiteral("errorMessage"), message}});
            emit errorOccurred(message);
            return;
        }
        QString error;
        const QList<DanmakuMatch> matches = parseDandanplayMatch(body, &error);
        if (!error.isEmpty()) {
            setMatchState(QVariantMap{
                {QStringLiteral("status"), StatusFailure},
                {QStringLiteral("matches"), QVariantList()},
                {QStringLiteral("errorMessage"), error}});
            emit errorOccurred(error);
            return;
        }
        QVariantList rows;
        for (const DanmakuMatch& match : matches) {
            rows.append(QVariantMap{
                {QStringLiteral("animeId"), match.animeId},
                {QStringLiteral("animeTitle"), match.animeTitle},
                {QStringLiteral("episodeId"),
                 QVariant::fromValue(static_cast<double>(match.episodeId))},
                {QStringLiteral("episodeTitle"), match.episodeTitle},
                {QStringLiteral("shift"), match.shift},
                {QStringLiteral("typeDescription"), match.typeDescription},
            });
        }
        setMatchState(QVariantMap{{QStringLiteral("status"), StatusSuccess},
                                   {QStringLiteral("matches"), rows},
                                   {QStringLiteral("errorMessage"), QString()}});
    });
}

bool DanmakuManager::loadLocalFile(const QUrl& url) {
    const QString path = url.isLocalFile() ? url.toLocalFile() : url.toString();
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        emit errorOccurred(QStringLiteral("无法打开弹幕文件: %1").arg(path));
        return false;
    }
    const QByteArray data = file.readAll();
    file.close();
    QString error;
    const QVector<DanmakuComment> comments = parseDanmakuXml(data, &error);
    if (!error.isEmpty() || comments.isEmpty()) {
        const QString message = error.isEmpty()
            ? QStringLiteral("弹幕文件为空")
            : QStringLiteral("弹幕文件解析失败: %1").arg(error);
        emit errorOccurred(message);
        return false;
    }
    setComments(comments, QFileInfo(path).fileName());
    emit infoMessage(QStringLiteral("已加载 %1 条弹幕").arg(comments.size()));
    return true;
}

bool DanmakuManager::exportToFile(const QUrl& url) {
    if (m_rawComments.isEmpty()) {
        emit errorOccurred(QStringLiteral("当前没有可导出的弹幕"));
        return false;
    }
    const QString path = url.isLocalFile() ? url.toLocalFile() : url.toString();
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        emit errorOccurred(QStringLiteral("无法写入弹幕文件: %1").arg(path));
        return false;
    }
    file.write(buildDanmakuXml(m_rawComments));
    file.close();
    emit infoMessage(QStringLiteral("弹幕已导出: %1").arg(path));
    return true;
}

} // namespace seal
