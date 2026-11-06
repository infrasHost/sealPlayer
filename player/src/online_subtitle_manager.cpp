#include "online_subtitle_manager.h"

#include "track_controller.h"

#include <QDir>
#include <QFile>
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

const QString kOpenSubtitlesSearch =
    QStringLiteral("https://api.opensubtitles.com/api/v1/subtitles");
const QString kOpenSubtitlesDownload =
    QStringLiteral("https://api.opensubtitles.com/api/v1/download");
const QString kAssrtSearch = QStringLiteral("https://api.assrt.net/v1/sub/search");
const QString kAssrtDetail = QStringLiteral("https://api.assrt.net/v1/sub/detail");

QJsonObject jsonBody(QNetworkReply* reply) {
    return QJsonDocument::fromJson(reply->readAll()).object();
}

QString transportError(QNetworkReply* reply) {
    const int status =
        reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (status > 0) return QStringLiteral("HTTP %1").arg(status);
    return reply->errorString();
}

} // namespace

OnlineSubtitleManager::OnlineSubtitleManager(Config config,
                                             TrackController* tracks,
                                             QObject* parent)
    : QObject(parent), m_config(std::move(config)), m_tracks(tracks) {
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
    setSearchState(StatusSkipped, {}, false, false, {});
    setFileSelection(QVariantMap{{QStringLiteral("visible"), false}});
    setProgress(0, 0);
}

// --- settings ------------------------------------------------------------

void OnlineSubtitleManager::loadSettings() {
    if (m_config.settingsPath.isEmpty()) return;
    QSettings settings(m_config.settingsPath, QSettings::IniFormat);
    m_provider = qBound(0, settings.value(QStringLiteral("provider"), m_provider).toInt(), 1);
    m_language = qBound(0, settings.value(QStringLiteral("language"), m_language).toInt(), 4);
}

void OnlineSubtitleManager::saveSettings() const {
    if (m_config.settingsPath.isEmpty()) return;
    QSettings settings(m_config.settingsPath, QSettings::IniFormat);
    settings.setValue(QStringLiteral("provider"), m_provider);
    settings.setValue(QStringLiteral("language"), m_language);
}

// --- state helpers --------------------------------------------------------

void OnlineSubtitleManager::setSearchState(
    int status, const QList<OnlineSubtitleResult>& results, bool hasMore,
    bool loadingMore, const QString& error) {
    QVariantList rows;
    for (const OnlineSubtitleResult& result : results) {
        rows.push_back(result.toVariant());
    }
    m_searchState = QVariantMap{
        {QStringLiteral("status"), status},
        {QStringLiteral("provider"), m_provider},
        {QStringLiteral("results"), rows},
        {QStringLiteral("errorMessage"), error},
        {QStringLiteral("pagination"),
         QVariantMap{
             {QStringLiteral("hasMore"), hasMore},
             {QStringLiteral("isLoadingMore"), loadingMore},
             {QStringLiteral("errorMessage"), loadingMore ? QString() : error},
         }},
    };
    emit searchStateChanged();
}

void OnlineSubtitleManager::setFileSelection(const QVariantMap& state) {
    m_fileSelection = state;
    if (!m_fileSelection.contains(QStringLiteral("visible"))) {
        m_fileSelection.insert(QStringLiteral("visible"), false);
    }
    if (!m_fileSelection.contains(QStringLiteral("loading"))) {
        m_fileSelection.insert(QStringLiteral("loading"), false);
    }
    if (!m_fileSelection.contains(QStringLiteral("errorMessage"))) {
        m_fileSelection.insert(QStringLiteral("errorMessage"), QString());
    }
    if (!m_fileSelection.contains(QStringLiteral("result"))) {
        m_fileSelection.insert(QStringLiteral("result"), QVariantMap());
    }
    if (!m_fileSelection.contains(QStringLiteral("files"))) {
        m_fileSelection.insert(QStringLiteral("files"), QVariantList());
    }
    emit fileSelectionStateChanged();
}

void OnlineSubtitleManager::setProgress(int completed, int total) {
    m_progress = QVariantMap{
        {QStringLiteral("completed"), completed},
        {QStringLiteral("total"), total},
    };
    emit downloadProgressChanged();
}

// --- requests -------------------------------------------------------------

void OnlineSubtitleManager::applyHeaders(QNetworkRequest& request,
                                         bool openSubtitles) const {
    request.setRawHeader(QByteArrayLiteral("Accept"),
                         QByteArrayLiteral("application/json"));
    request.setRawHeader(QByteArrayLiteral("User-Agent"),
                         m_config.userAgent.toUtf8());
    if (openSubtitles) {
        request.setRawHeader(QByteArrayLiteral("Api-Key"),
                             m_config.openSubtitlesApiKey.toUtf8());
    } else {
        request.setRawHeader(
            QByteArrayLiteral("Authorization"),
            QByteArrayLiteral("Bearer ") + m_config.assrtToken.toUtf8());
    }
    if (m_config.ignoreCertificateErrors) {
        QSslConfiguration ssl = request.sslConfiguration();
        ssl.setPeerVerifyMode(QSslSocket::VerifyNone);
        request.setSslConfiguration(ssl);
    }
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setTransferTimeout(30000);
}

QNetworkReply* OnlineSubtitleManager::get(const QUrl& url, bool openSubtitles) {
    QNetworkRequest request(url);
    applyHeaders(request, openSubtitles);
    return m_nam.get(request);
}

QNetworkReply* OnlineSubtitleManager::postJson(const QUrl& url,
                                               const QByteArray& body) {
    QNetworkRequest request(url);
    applyHeaders(request, true);
    request.setHeader(QNetworkRequest::ContentTypeHeader,
                      QStringLiteral("application/json"));
    return m_nam.post(request, body);
}

QUrl OnlineSubtitleManager::openSubtitlesSearchUrl(const QString& keyword) const {
    QUrl url(kOpenSubtitlesSearch);
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("languages"),
                       openSubtitlesLanguageCode(m_language));
    query.addQueryItem(QStringLiteral("query"), keyword);
    url.setQuery(query);
    return url;
}

QUrl OnlineSubtitleManager::assrtSearchUrl(const QString& keyword, int pos) const {
    QUrl url(kAssrtSearch);
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("q"), keyword);
    query.addQueryItem(QStringLiteral("cnt"), QString::number(kAssrtPageSize));
    query.addQueryItem(QStringLiteral("pos"), QString::number(pos));
    url.setQuery(query);
    return url;
}

// --- search ---------------------------------------------------------------

void OnlineSubtitleManager::prepareForCurrentPlayback(const QString& keyword) {
    const QString trimmed = keyword.trimmed();
    if (trimmed.isEmpty()) return;
    // `keyword` is derived per item (series + SxxEyy / movie name), so a
    // change in it means the playback item changed. Re-seed for the new
    // episode instead of only when the box happens to be empty.
    if (trimmed == m_autoKeyword) {
        // Same item as the last seed: keep whatever is in the box so a keyword
        // the user typed is never clobbered by a repeated panel open.
        return;
    }
    // An item change re-seeds the default keyword, but only if the user has
    // not manually edited it (m_keyword still equals our last auto value or is
    // empty). Otherwise the user's keyword wins.
    const bool userEdited = !m_keyword.isEmpty() && m_keyword != m_autoKeyword;
    m_autoKeyword = trimmed;
    if (userEdited) return;
    m_keyword = trimmed;
    emit keywordChanged();
}

void OnlineSubtitleManager::search(const QString& keyword) {
    const QString trimmed = keyword.trimmed();
    if (trimmed != m_keyword) {
        m_keyword = trimmed;
        emit keywordChanged();
    }
    if (trimmed.isEmpty()) {
        ++m_searchSerial;
        m_results.clear();
        setSearchState(StatusSkipped, {}, false, false, {});
        return;
    }
    runSearch(trimmed, false);
}

void OnlineSubtitleManager::retrySearch() {
    if (!m_keyword.isEmpty()) runSearch(m_keyword, false);
}

void OnlineSubtitleManager::loadMore() {
    if (m_provider != static_cast<int>(OnlineSubtitleProvider::Assrt)) return;
    if (m_keyword.isEmpty()) return;
    runSearch(m_keyword, true);
}

void OnlineSubtitleManager::updateProvider(int provider) {
    provider = qBound(0, provider, 1);
    if (provider == m_provider) return;
    m_provider = provider;
    emit providerChanged();
    saveSettings();
    if (!m_keyword.isEmpty()) runSearch(m_keyword, false);
}

void OnlineSubtitleManager::updateLanguage(int language) {
    language = qBound(0, language, 4);
    if (language == m_language) return;
    m_language = language;
    emit languageChanged();
    saveSettings();
    if (m_provider == static_cast<int>(OnlineSubtitleProvider::OpenSubtitles) &&
        !m_keyword.isEmpty()) {
        runSearch(m_keyword, false);
    }
}

void OnlineSubtitleManager::runSearch(const QString& keyword, bool append) {
    const bool openSubtitles =
        m_provider == static_cast<int>(OnlineSubtitleProvider::OpenSubtitles);
    if (openSubtitles ? !openSubtitlesConfigured() : !assrtConfigured()) {
        m_results.clear();
        setSearchState(StatusFailure, {}, false, false,
                       openSubtitles
                           ? QStringLiteral("OpenSubtitles API key not set")
                           : QStringLiteral("ASSRT token not set"));
        return;
    }
    const int serial = ++m_searchSerial;
    if (!append) {
        m_results.clear();
        m_assrtPos = 0;
        setSearchState(StatusLoading, {}, false, false, {});
    } else {
        setSearchState(StatusSuccess, m_results, true, true, {});
    }
    m_lastKeyword = keyword;
    QNetworkReply* reply =
        openSubtitles ? get(openSubtitlesSearchUrl(keyword), true)
                      : get(assrtSearchUrl(keyword, m_assrtPos), false);
    QObject::connect(reply, &QNetworkReply::finished, this,
                     [this, reply, serial, openSubtitles, append]() {
        reply->deleteLater();
        if (serial != m_searchSerial) return; // superseded
        OnlineSubtitleSearchPage page;
        const QJsonObject body = jsonBody(reply);
        if (openSubtitles) {
            page = parseOpenSubtitlesSearch(body);
            page.hasMore = false; // one page for OpenSubtitles (reference UI)
        } else {
            page = parseAssrtSearch(body, kAssrtPageSize);
        }
        if (reply->error() != QNetworkReply::NoError && page.error.isEmpty()) {
            page.error = transportError(reply);
        }
        if (!page.error.isEmpty()) {
            if (append) {
                setSearchState(StatusSuccess, m_results, true, false, page.error);
            } else {
                setSearchState(StatusFailure, {}, false, false, page.error);
            }
            return;
        }
        m_results += page.results;
        m_assrtPos += page.results.size();
        setSearchState(StatusSuccess, m_results, page.hasMore, false, {});
    });
}

// --- download -------------------------------------------------------------

void OnlineSubtitleManager::download(const QVariantMap& resultMap, bool primary) {
    if (m_downloading) return;
    const OnlineSubtitleResult result = OnlineSubtitleResult::fromVariant(resultMap);
    if (result.provider == static_cast<int>(OnlineSubtitleProvider::Assrt)) {
        fetchAssrtDetail(result, primary);
        return;
    }
    if (result.files.isEmpty()) {
        emit downloadFailed(QStringLiteral("Invalid OpenSubtitles file id"));
        return;
    }
    emit directSubtitleDownloadStarted();
    startDownloads(result, {result.files.first()}, primary);
}

void OnlineSubtitleManager::fetchAssrtDetail(const OnlineSubtitleResult& base,
                                             bool primary) {
    if (base.id.isEmpty()) {
        emit downloadFailed(QStringLiteral("Invalid ASSRT subtitle id"));
        return;
    }
    // Tag this detail request so a reply for a superseded selection cannot
    // update the panel (mirrors the runSearch / m_searchSerial guard).
    const int serial = ++m_detailSerial;
    setFileSelection(QVariantMap{
        {QStringLiteral("visible"), true},
        {QStringLiteral("loading"), true},
        {QStringLiteral("result"), base.toVariant()},
        {QStringLiteral("primary"), primary},
    });
    QUrl url(kAssrtDetail);
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("id"), base.id);
    url.setQuery(query);
    QNetworkReply* reply = get(url, false);
    QObject::connect(reply, &QNetworkReply::finished, this,
                     [this, reply, base, primary, serial]() {
        reply->deleteLater();
        if (serial != m_detailSerial) return; // superseded by a newer detail request
        // The selection may have changed while loading: only the result whose
        // id is still selected may write to the file-selection panel.
        const QString selectedId =
            m_fileSelection.value(QStringLiteral("result")).toMap()
                .value(QStringLiteral("id")).toString();
        if (selectedId != base.id) return;
        if (!m_fileSelection.value(QStringLiteral("visible")).toBool()) return;
        QString error;
        const OnlineSubtitleResult detail =
            parseAssrtDetail(jsonBody(reply), base, &error);
        if (reply->error() != QNetworkReply::NoError && error.isEmpty()) {
            error = transportError(reply);
        }
        if (error.isEmpty() && detail.files.size() == 1 &&
            isArchiveFileName(detail.files.first().fileName)) {
            error = QStringLiteral("archive subtitles are not supported");
        }
        if (!error.isEmpty()) {
            setFileSelection(QVariantMap{
                {QStringLiteral("visible"), true},
                {QStringLiteral("loading"), false},
                {QStringLiteral("errorMessage"), error},
                {QStringLiteral("result"), base.toVariant()},
                {QStringLiteral("primary"), primary},
            });
            return;
        }
        if (detail.files.size() == 1) {
            // Nothing to choose: download straight away.
            setFileSelection(QVariantMap{{QStringLiteral("visible"), false}});
            emit directSubtitleDownloadStarted();
            startDownloads(detail, detail.files, primary);
            return;
        }
        QVariantList files;
        for (const OnlineSubtitleFile& file : detail.files) {
            files.push_back(QVariantMap{
                {QStringLiteral("file"),
                 QVariantMap{
                     {QStringLiteral("id"), file.id},
                     {QStringLiteral("fileName"), file.fileName},
                     {QStringLiteral("url"), file.url},
                 }},
                {QStringLiteral("selected"), !isArchiveFileName(file.fileName)},
            });
        }
        setFileSelection(QVariantMap{
            {QStringLiteral("visible"), true},
            {QStringLiteral("loading"), false},
            {QStringLiteral("result"), detail.toVariant()},
            {QStringLiteral("files"), files},
            {QStringLiteral("primary"), primary},
        });
    });
}

void OnlineSubtitleManager::cancelFileSelection() {
    if (m_downloading) return;
    ++m_detailSerial; // invalidate any in-flight /sub/detail reply
    setFileSelection(QVariantMap{{QStringLiteral("visible"), false}});
}

void OnlineSubtitleManager::updateFileSelection(const QString& fileId,
                                                bool selected) {
    if (m_downloading) return;
    QVariantList files = m_fileSelection.value(QStringLiteral("files")).toList();
    for (QVariant& entry : files) {
        QVariantMap map = entry.toMap();
        if (map.value(QStringLiteral("file")).toMap().value(QStringLiteral("id")).toString() != fileId) {
            continue;
        }
        map.insert(QStringLiteral("selected"), selected);
        entry = map;
    }
    QVariantMap state = m_fileSelection;
    state.insert(QStringLiteral("files"), files);
    setFileSelection(state);
}

void OnlineSubtitleManager::updateAllFileSelection(bool selected) {
    if (m_downloading) return;
    QVariantList files = m_fileSelection.value(QStringLiteral("files")).toList();
    for (QVariant& entry : files) {
        QVariantMap map = entry.toMap();
        map.insert(QStringLiteral("selected"), selected);
        entry = map;
    }
    QVariantMap state = m_fileSelection;
    state.insert(QStringLiteral("files"), files);
    setFileSelection(state);
}

void OnlineSubtitleManager::confirmFileSelection() {
    if (m_downloading) return;
    const OnlineSubtitleResult result = OnlineSubtitleResult::fromVariant(
        m_fileSelection.value(QStringLiteral("result")).toMap());
    QList<OnlineSubtitleFile> selected;
    const QVariantList files = m_fileSelection.value(QStringLiteral("files")).toList();
    for (const QVariant& entry : files) {
        const QVariantMap map = entry.toMap();
        if (!map.value(QStringLiteral("selected")).toBool()) continue;
        const QVariantMap file = map.value(QStringLiteral("file")).toMap();
        selected.push_back(OnlineSubtitleFile{
            file.value(QStringLiteral("id")).toString(),
            file.value(QStringLiteral("fileName")).toString(),
            file.value(QStringLiteral("url")).toString(),
        });
    }
    if (selected.isEmpty()) return;
    startDownloads(result, selected,
                   m_fileSelection.value(QStringLiteral("primary"), true).toBool());
}

void OnlineSubtitleManager::startDownloads(
    const OnlineSubtitleResult& result, const QList<OnlineSubtitleFile>& files,
    bool primary) {
    m_downloading = true;
    m_pending = Pending{result, files, primary, 0, 0};
    setProgress(0, files.size());
    for (const OnlineSubtitleFile& file : files) {
        downloadFile(file, result.provider);
    }
}

void OnlineSubtitleManager::downloadFile(const OnlineSubtitleFile& file,
                                         int provider) {
    if (provider == static_cast<int>(OnlineSubtitleProvider::Assrt)) {
        fetchBytes(QUrl(file.url), file.fileName);
        return;
    }
    // OpenSubtitles: resolve the temporary link first.
    const QJsonObject body{{QStringLiteral("file_id"), file.id.toInt()}};
    QNetworkReply* reply =
        postJson(QUrl(kOpenSubtitlesDownload), QJsonDocument(body).toJson());
    QObject::connect(reply, &QNetworkReply::finished, this,
                     [this, reply, file]() {
        reply->deleteLater();
        const OnlineSubtitleDownloadLink link =
            parseOpenSubtitlesDownload(jsonBody(reply));
        if (!link.error.isEmpty()) {
            finishOne(false, reply->error() != QNetworkReply::NoError &&
                                     link.error.startsWith(QLatin1String("Failed"))
                                 ? transportError(reply)
                                 : link.error);
            return;
        }
        fetchBytes(QUrl(link.link),
                   link.fileName.isEmpty() ? file.fileName : link.fileName);
    });
}

void OnlineSubtitleManager::fetchBytes(const QUrl& url, const QString& fileName) {
    QNetworkRequest request(url);
    request.setRawHeader(QByteArrayLiteral("User-Agent"),
                         m_config.userAgent.toUtf8());
    if (m_config.ignoreCertificateErrors) {
        QSslConfiguration ssl = request.sslConfiguration();
        ssl.setPeerVerifyMode(QSslSocket::VerifyNone);
        request.setSslConfiguration(ssl);
    }
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setTransferTimeout(60000);
    QNetworkReply* reply = m_nam.get(request);
    QObject::connect(reply, &QNetworkReply::finished, this,
                     [this, reply, fileName]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            finishOne(false, transportError(reply));
            return;
        }
        const QByteArray bytes = reply->readAll();
        if (bytes.isEmpty()) {
            finishOne(false, QStringLiteral("empty subtitle file"));
            return;
        }
        saveAndAdd(bytes, fileName);
    });
}

void OnlineSubtitleManager::saveAndAdd(const QByteArray& bytes,
                                       const QString& fileName) {
    const QString name = subtitleLocalFileName(
        fileName, QStringLiteral("subtitle_%1.srt").arg(m_pending.completed + 1));
    if (isArchiveFileName(name)) {
        finishOne(false, QStringLiteral("archive subtitles are not supported"));
        return;
    }
    QDir dir(m_config.downloadDir);
    if (!dir.mkpath(QStringLiteral("."))) {
        finishOne(false, QStringLiteral("cannot create download directory"));
        return;
    }
    // Avoid clobbering a same-named file from an earlier download.
    QString path = dir.filePath(name);
    for (int n = 1; QFile::exists(path); ++n) {
        const int dot = name.lastIndexOf(QLatin1Char('.'));
        path = dir.filePath(dot > 0 ? QStringLiteral("%1 (%2)%3")
                                          .arg(name.left(dot))
                                          .arg(n)
                                          .arg(name.mid(dot))
                                    : QStringLiteral("%1 (%2)").arg(name).arg(n));
    }
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size()) {
        finishOne(false, QStringLiteral("cannot write subtitle file"));
        return;
    }
    file.close();
    // The first file becomes the chosen (primary / secondary) track; extra
    // files from an archive are added alongside as secondary candidates.
    const bool secondary = !m_pending.primary || m_pending.completed > 0;
    if (m_tracks) m_tracks->addLocalSubtitle(QUrl::fromLocalFile(path), secondary);
    finishOne(true, {});
}

void OnlineSubtitleManager::finishOne(bool ok, const QString& error) {
    if (ok) {
        ++m_pending.completed;
    } else {
        ++m_pending.failed;
    }
    const int done = m_pending.completed + m_pending.failed;
    setProgress(done, m_pending.files.size());
    if (!ok) emit downloadFailed(error);
    if (done < m_pending.files.size()) return;
    m_downloading = false;
    setProgress(0, 0);
    if (m_pending.completed > 0) {
        setFileSelection(QVariantMap{{QStringLiteral("visible"), false}});
        emit subtitleDownloadCompleted(m_pending.completed);
    }
}

} // namespace seal
