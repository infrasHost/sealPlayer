#pragma once

#include "online_subtitle_contract.h"

#include <QNetworkAccessManager>
#include <QObject>
#include <QString>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

#include <functional>

class QNetworkReply;

namespace seal {

class TrackController;

/// Online subtitle search (mirrors the reference OnlineSubtitleManager):
/// searches OpenSubtitles / ASSRT, downloads the chosen file into a temp
/// directory and hands it to the TrackController as an external subtitle.
///
/// State is exposed as plain QVariantMaps so the QML panel can bind to it the
/// way the reference OnlineSubtitleSearch.qml does:
///   searchState        {status, provider, results[], pagination{hasMore,
///                       isLoadingMore, errorMessage}}
///   fileSelectionState {visible, loading, errorMessage, result, files[{file,
///                       selected}]}
///   downloadProgress   {completed, total}
class OnlineSubtitleManager : public QObject {
    Q_OBJECT
    Q_PROPERTY(int provider READ provider NOTIFY providerChanged)
    Q_PROPERTY(int language READ language NOTIFY languageChanged)
    Q_PROPERTY(QString keyword READ keyword NOTIFY keywordChanged)
    Q_PROPERTY(bool openSubtitlesConfigured READ openSubtitlesConfigured CONSTANT)
    Q_PROPERTY(bool assrtConfigured READ assrtConfigured CONSTANT)
    Q_PROPERTY(QVariantMap searchState READ searchState NOTIFY searchStateChanged)
    Q_PROPERTY(QVariantMap fileSelectionState READ fileSelectionState NOTIFY fileSelectionStateChanged)
    Q_PROPERTY(QVariantMap downloadProgress READ downloadProgress NOTIFY downloadProgressChanged)

public:
    enum Status { StatusLoading = 0, StatusSuccess = 1, StatusFailure = 2, StatusSkipped = 3 };
    Q_ENUM(Status)

    struct Config {
        QString openSubtitlesApiKey;
        QString assrtToken;
        QString httpProxy;
        bool ignoreCertificateErrors = false;
        QString userAgent = QStringLiteral("sealPlayer v1.0");
        /// Where downloaded subtitles are written.
        QString downloadDir;
        /// Persists provider / language between sessions.
        QString settingsPath;
    };

    static constexpr int kAssrtPageSize = 15;

    OnlineSubtitleManager(Config config, TrackController* tracks,
                          QObject* parent = nullptr);

    int provider() const { return m_provider; }
    int language() const { return m_language; }
    QString keyword() const { return m_keyword; }
    bool openSubtitlesConfigured() const { return !m_config.openSubtitlesApiKey.isEmpty(); }
    bool assrtConfigured() const { return !m_config.assrtToken.isEmpty(); }
    QVariantMap searchState() const { return m_searchState; }
    QVariantMap fileSelectionState() const { return m_fileSelection; }
    QVariantMap downloadProgress() const { return m_progress; }

    /// Seed the keyword from the item being played (called when the panel
    /// opens). `keyword` is derived per item ("剧名 SxxEyy" / 片名), so a
    /// change in it signals an episode switch and re-seeds across episodes
    /// (rather than only when the box happens to be empty). A keyword the
    /// user typed manually is never overwritten.
    Q_INVOKABLE void prepareForCurrentPlayback(const QString& keyword);
    Q_INVOKABLE void search(const QString& keyword);
    Q_INVOKABLE void retrySearch();
    Q_INVOKABLE void loadMore();
    Q_INVOKABLE void updateProvider(int provider);
    Q_INVOKABLE void updateLanguage(int language);

    /// Row click: OpenSubtitles downloads the first file directly; ASSRT
    /// fetches the detail and, for multi-file archives, opens the selection
    /// page.
    Q_INVOKABLE void download(const QVariantMap& result, bool primary);
    Q_INVOKABLE void cancelFileSelection();
    Q_INVOKABLE void updateFileSelection(const QString& fileId, bool selected);
    Q_INVOKABLE void updateAllFileSelection(bool selected);
    Q_INVOKABLE void confirmFileSelection();

    // Exposed for the tests: the URLs / bodies that would be requested.
    QUrl openSubtitlesSearchUrl(const QString& keyword) const;
    QUrl assrtSearchUrl(const QString& keyword, int pos) const;

signals:
    void providerChanged();
    void languageChanged();
    void keywordChanged();
    void searchStateChanged();
    void fileSelectionStateChanged();
    void downloadProgressChanged();
    /// A single-file download began (the panel closes).
    void directSubtitleDownloadStarted();
    /// Every selected file was added to the player.
    void subtitleDownloadCompleted(int count);
    void downloadFailed(const QString& message);

private:
    struct Pending {
        OnlineSubtitleResult result;
        QList<OnlineSubtitleFile> files;
        bool primary = true;
        int completed = 0;
        int failed = 0;
    };

    void runSearch(const QString& keyword, bool append);
    void setSearchState(int status, const QList<OnlineSubtitleResult>& results,
                        bool hasMore, bool loadingMore, const QString& error);
    void setFileSelection(const QVariantMap& state);
    void setProgress(int completed, int total);
    void loadSettings();
    void saveSettings() const;

    QNetworkReply* get(const QUrl& url, bool openSubtitles);
    QNetworkReply* postJson(const QUrl& url, const QByteArray& body);
    void applyHeaders(QNetworkRequest& request, bool openSubtitles) const;
    void fetchAssrtDetail(const OnlineSubtitleResult& base, bool primary);
    void startDownloads(const OnlineSubtitleResult& result,
                        const QList<OnlineSubtitleFile>& files, bool primary);
    void downloadFile(const OnlineSubtitleFile& file, int provider);
    void fetchBytes(const QUrl& url, const QString& fileName);
    void finishOne(bool ok, const QString& error);
    void saveAndAdd(const QByteArray& bytes, const QString& fileName);

    Config m_config;
    TrackController* m_tracks;
    QNetworkAccessManager m_nam;
    int m_provider = static_cast<int>(OnlineSubtitleProvider::OpenSubtitles);
    int m_language = static_cast<int>(OnlineSubtitleLanguage::SimplifiedChinese);
    QString m_keyword;
    QString m_lastKeyword;
    // Item-derived keyword last used as a seed; doubles as the item identity
    // proxy for detecting episode switches in prepareForCurrentPlayback().
    QString m_autoKeyword;
    int m_searchSerial = 0;
    // Serial for in-flight ASSRT /sub/detail requests (mirrors m_searchSerial):
    // stale replies must not update the file-selection panel.
    int m_detailSerial = 0;
    QList<OnlineSubtitleResult> m_results;
    int m_assrtPos = 0;
    QVariantMap m_searchState;
    QVariantMap m_fileSelection;
    QVariantMap m_progress;
    Pending m_pending;
    bool m_downloading = false;
};

} // namespace seal
