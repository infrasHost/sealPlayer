#pragma once

#include <QJsonArray>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QObject>
#include <QString>

#include <functional>

namespace seal {

/// Minimal asynchronous Emby REST client for the calls the player issues on
/// its own: refreshing the episode list and negotiating a new PlaybackInfo when
/// the user switches episode / version inside the player. Playback *reporting*
/// stays in the shell (docs/protocol.md §4).
///
/// Mirrors the reference player (HillsPlayer.exe `Repository`), which sends
/// `X-Emby-Authorization` + `X-Emby-Token` and hits
///   GET  /emby/Shows/{SeriesId}/Episodes?UserId=&Fields=…&EnableImageTypes=…
///   POST /emby/Items/{Id}/PlaybackInfo   {UserId, DeviceProfile, IsPlayback…}
class EmbyApi : public QObject {
    Q_OBJECT
public:
    struct Config {
        QString serverUrl;
        QString userId;
        QString accessToken;
        QString deviceId;
        QString clientName = QStringLiteral("sealPlayer");
        QString deviceName = QStringLiteral("Windows");
        QString clientVersion = QStringLiteral("1.0.0");
        QString httpProxy;              // empty = direct
        bool ignoreCertificateErrors = false;
        /// Allow HTTP/2 for the requests (reference: 使用HTTP/2协议). The
        /// media stream itself is fetched by mpv, which cannot speak HTTP/2.
        bool http2Enabled = true;
    };

    /// Result of a request: [ok] false when the transport failed, the server
    /// answered outside 2xx, or the body was not the expected JSON shape.
    struct Result {
        bool ok = false;
        int status = 0;
        QString error;
        QJsonObject object;
        QJsonArray array; // "Items" of a list response
    };
    using Callback = std::function<void(const Result&)>;

    explicit EmbyApi(Config config, QObject* parent = nullptr);

    const Config& config() const { return m_config; }
    /// Switch every request to another base URL (server route switch).
    void setServerUrl(const QString& serverUrl);

    /// GET /Shows/{seriesId}/Episodes for the whole series (all seasons), with
    /// the fields the playlist needs (UserData, images, runtime).
    void getEpisodes(const QString& seriesId, Callback callback);

    /// POST /Items/{itemId}/PlaybackInfo. [request] is merged over the base
    /// body {UserId, DeviceProfile, IsPlayback:true}.
    void postPlaybackInfo(const QString& itemId, const QJsonObject& deviceProfile,
                          const QJsonObject& request, Callback callback);

    /// Absolute URL of an item image, e.g. Primary poster / episode thumb.
    QString imageUrl(const QString& itemId, const QString& type,
                     const QString& tag, int maxWidth, int maxHeight) const;

    /// GET [path] (server-relative) with [query]; parses JSON.
    void get(const QString& path, const QList<QPair<QString, QString>>& query,
             Callback callback);
    /// POST [path] with a JSON body; parses JSON.
    void post(const QString& path, const QJsonObject& body, Callback callback);

private:
    QNetworkRequest makeRequest(const QString& path,
                                const QList<QPair<QString, QString>>& query) const;
    void finish(QNetworkReply* reply, Callback callback);

    Config m_config;
    QNetworkAccessManager m_nam;
};

} // namespace seal
