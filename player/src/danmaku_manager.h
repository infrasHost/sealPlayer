#pragma once

#include "danmaku_contract.h"

#include <QNetworkAccessManager>
#include <QObject>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

class QNetworkReply;

namespace seal {

/// Danmaku (bullet comments) support, modelled after the reference player's
/// DanmuManager: the dandanplay service provides the comments, local XML
/// files can be loaded instead, and the comments are rendered over the video
/// by qml/DanmakuOverlay.qml.
///
/// The manager owns everything that is not rendering: searching dandanplay,
/// fetching a series / episode, matching the current file against dandanplay,
/// parsing local XML, exporting, and the user settings (persisted in
/// `danmu_config.ini`).
///
/// The dandanplay API v2 requires an application id and secret; they are
/// signed into every request (X-AppId / X-Timestamp / X-Signature). Both are
/// part of the settings, so the user can enter them in the danmaku panel.
class DanmakuManager : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool visible READ visible NOTIFY settingsChanged)
    Q_PROPERTY(bool enabled READ enabled NOTIFY settingsChanged)
    Q_PROPERTY(bool credentialsConfigured READ credentialsConfigured NOTIFY settingsChanged)
    Q_PROPERTY(int commentCount READ commentCount NOTIFY commentsChanged)
    Q_PROPERTY(QString sourceTitle READ sourceTitle NOTIFY commentsChanged)
    Q_PROPERTY(QString currentTitle READ currentTitle WRITE setCurrentTitle NOTIFY currentTitleChanged)
    Q_PROPERTY(QVariantList comments READ comments NOTIFY commentsChanged)
    Q_PROPERTY(QVariantMap settings READ settings NOTIFY settingsChanged)
    Q_PROPERTY(QVariantMap searchState READ searchState NOTIFY searchStateChanged)
    Q_PROPERTY(QVariantMap detailsState READ detailsState NOTIFY detailsStateChanged)
    Q_PROPERTY(QVariantMap matchState READ matchState NOTIFY matchStateChanged)

public:
    enum Status { StatusIdle = 0, StatusLoading = 1, StatusSuccess = 2, StatusFailure = 3 };
    Q_ENUM(Status)

    struct Config {
        QString httpProxy;
        bool ignoreCertificateErrors = false;
        QString userAgent = QStringLiteral("sealPlayer v1.0");
        /// Where the settings are persisted (ini file).
        QString settingsPath;
    };

    explicit DanmakuManager(Config config, QObject* parent = nullptr);

    bool visible() const { return m_settings.enabled && m_visible; }
    bool enabled() const { return m_settings.enabled; }
    bool credentialsConfigured() const { return !m_settings.appId.isEmpty(); }
    int commentCount() const { return static_cast<int>(m_comments.size()); }
    QString sourceTitle() const { return m_sourceTitle; }
    QString currentTitle() const { return m_currentTitle; }
    void setCurrentTitle(const QString& title);
    QVariantList comments() const { return m_comments; }
    QVariantMap settings() const { return m_settings.toMap(); }
    QVariantMap searchState() const { return m_searchState; }
    QVariantMap detailsState() const { return m_detailsState; }
    QVariantMap matchState() const { return m_matchState; }

    /// Change one setting (by the key used in `settings()`) and persist it.
    Q_INVOKABLE void updateSetting(const QString& key, const QVariant& value);
    /// Show / hide the comments without losing the loaded file.
    Q_INVOKABLE void toggleVisible();
    Q_INVOKABLE void setVisible(bool visible);

    /// dandanplay: search for a series by name.
    Q_INVOKABLE void searchAnime(const QString& keyword);
    /// dandanplay: list the episodes of a series.
    Q_INVOKABLE void loadAnimeDetails(int animeId);
    /// dandanplay: load the comments of one episode.
    Q_INVOKABLE void loadEpisode(qint64 episodeId, const QString& animeTitle,
                                 const QString& episodeTitle);
    /// dandanplay: match the playing file by name and offer the candidates.
    Q_INVOKABLE void matchFile(const QString& fileName, double durationSeconds);
    /// Load a local dandanplay XML file.
    Q_INVOKABLE bool loadLocalFile(const QUrl& url);
    /// Write the loaded comments back into a dandanplay XML file.
    Q_INVOKABLE bool exportToFile(const QUrl& url);
    /// Drop the loaded comments.
    Q_INVOKABLE void clearComments();

    /// The URL that would be requested (exposed for the tests).
    QUrl searchUrl(const QString& keyword) const;
    QUrl commentUrl(qint64 episodeId) const;
    /// File name suggested when exporting the loaded comments.
    Q_INVOKABLE QString suggestedExportFileName() const;

signals:
    void commentsChanged();
    void settingsChanged();
    void searchStateChanged();
    void detailsStateChanged();
    void matchStateChanged();
    void currentTitleChanged();
    void errorOccurred(const QString& message);
    void infoMessage(const QString& message);

private:
    void loadSettings();
    void saveSettings() const;
    void setSearchState(const QVariantMap& state);
    void setDetailsState(const QVariantMap& state);
    void setMatchState(const QVariantMap& state);
    void setComments(const QVector<DanmakuComment>& comments,
                     const QString& sourceTitle);
    void publishComments();

    QNetworkReply* sendGet(const QUrl& url);
    QNetworkReply* sendPost(const QUrl& url, const QByteArray& body);
    void applyAuth(QNetworkRequest& request, const QString& path) const;
    QString apiErrorMessage(QNetworkReply* reply) const;

    Config m_config;
    DanmakuSettings m_settings;
    bool m_visible = true;
    QNetworkAccessManager m_nam;

    QVector<DanmakuComment> m_rawComments;
    QVariantList m_comments;
    QString m_sourceTitle;
    QString m_currentTitle;

    QVariantMap m_searchState;
    QVariantMap m_detailsState;
    QVariantMap m_matchState;
};

} // namespace seal
