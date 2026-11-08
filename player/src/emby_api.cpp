#include "emby_api.h"

#include <QJsonDocument>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSslConfiguration>
#include <QUrl>
#include <QUrlQuery>

namespace seal {

namespace {

QString trimSlashes(QString url) {
    while (url.endsWith(QLatin1Char('/'))) url.chop(1);
    return url;
}

} // namespace

void EmbyApi::setServerUrl(const QString& serverUrl) {
    m_config.serverUrl = trimSlashes(serverUrl.trimmed());
}

EmbyApi::EmbyApi(Config config, QObject* parent)
    : QObject(parent), m_config(std::move(config)) {
    m_config.serverUrl = trimSlashes(m_config.serverUrl);
    if (!m_config.httpProxy.isEmpty()) {
        const QUrl proxyUrl(m_config.httpProxy);
        if (proxyUrl.isValid() && !proxyUrl.host().isEmpty()) {
            QNetworkProxy proxy(QNetworkProxy::HttpProxy, proxyUrl.host(),
                                static_cast<quint16>(proxyUrl.port(8080)),
                                proxyUrl.userName(), proxyUrl.password());
            m_nam.setProxy(proxy);
        }
    }
}

QNetworkRequest EmbyApi::makeRequest(
    const QString& path, const QList<QPair<QString, QString>>& query) const {
    QUrl url(m_config.serverUrl + path);
    if (!query.isEmpty()) {
        QUrlQuery q(url);
        for (const auto& kv : query) q.addQueryItem(kv.first, kv.second);
        url.setQuery(q);
    }
    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::ContentTypeHeader,
                      QStringLiteral("application/json"));
    request.setRawHeader(QByteArrayLiteral("Accept"),
                         QByteArrayLiteral("application/json"));
    // Same header pair the Dart EmbyClient sends (emby_auth.dart).
    const QString authorization =
        QStringLiteral("Emby UserId=\"%1\", Client=\"%2\", Device=\"%3\", "
                       "DeviceId=\"%4\", Version=\"%5\", Token=\"%6\"")
            .arg(m_config.userId, m_config.clientName, m_config.deviceName,
                 m_config.deviceId, m_config.clientVersion,
                 m_config.accessToken);
    request.setRawHeader(QByteArrayLiteral("X-Emby-Authorization"),
                         authorization.toUtf8());
    request.setRawHeader(QByteArrayLiteral("X-Emby-Token"),
                         m_config.accessToken.toUtf8());
    if (m_config.ignoreCertificateErrors) {
        QSslConfiguration ssl = request.sslConfiguration();
        ssl.setPeerVerifyMode(QSslSocket::VerifyNone);
        request.setSslConfiguration(ssl);
    }
    if (m_config.http2Enabled) {
        // Qt negotiates HTTP/2 over TLS (ALPN) when the server offers it.
        request.setAttribute(QNetworkRequest::Http2AllowedAttribute, true);
    }
    request.setTransferTimeout(30000);
    return request;
}

void EmbyApi::finish(QNetworkReply* reply, Callback callback) {
    QObject::connect(reply, &QNetworkReply::finished, this,
                     [reply, callback = std::move(callback)]() {
        Result result;
        result.status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute)
                            .toInt();
        const QByteArray body = reply->readAll();
        if (reply->error() != QNetworkReply::NoError &&
            (result.status < 200 || result.status >= 300)) {
            result.error = QStringLiteral("%1 (HTTP %2)")
                               .arg(reply->errorString())
                               .arg(result.status);
        } else if (result.status < 200 || result.status >= 300) {
            result.error = QStringLiteral("HTTP %1").arg(result.status);
        } else if (!body.trimmed().isEmpty()) {
            QJsonParseError parseError{};
            const QJsonDocument doc = QJsonDocument::fromJson(body, &parseError);
            if (parseError.error != QJsonParseError::NoError) {
                result.error = QStringLiteral("invalid JSON: %1")
                                   .arg(parseError.errorString());
            } else {
                result.ok = true;
                if (doc.isObject()) {
                    result.object = doc.object();
                    result.array =
                        result.object.value(QStringLiteral("Items")).toArray();
                } else if (doc.isArray()) {
                    result.array = doc.array();
                }
            }
        } else {
            result.ok = true;
        }
        reply->deleteLater();
        if (callback) callback(result);
    });
}

void EmbyApi::get(const QString& path,
                  const QList<QPair<QString, QString>>& query,
                  Callback callback) {
    finish(m_nam.get(makeRequest(path, query)), std::move(callback));
}

void EmbyApi::post(const QString& path, const QJsonObject& body,
                   Callback callback) {
    finish(m_nam.post(makeRequest(path, {}),
                      QJsonDocument(body).toJson(QJsonDocument::Compact)),
           std::move(callback));
}

void EmbyApi::getEpisodes(const QString& seriesId, Callback callback) {
    // Field set taken from the reference player's request so the playlist has
    // chapters, user data and artwork for every episode.
    get(QStringLiteral("/Shows/%1/Episodes").arg(seriesId),
        {
            {QStringLiteral("UserId"), m_config.userId},
            {QStringLiteral("Fields"),
             QStringLiteral("Chapters,ProviderIds,PrimaryImageAspectRatio,"
                            "CommunityRating,PremiereDate,Genres,Overview,"
                            "ProductionYear,People")},
            {QStringLiteral("EnableImageTypes"),
             QStringLiteral("Primary,Backdrop,Thumb,Logo")},
            {QStringLiteral("ImageTypeLimit"), QStringLiteral("1")},
        },
        std::move(callback));
}

void EmbyApi::postPlaybackInfo(const QString& itemId,
                               const QJsonObject& deviceProfile,
                               const QJsonObject& request, Callback callback) {
    QJsonObject body;
    body.insert(QStringLiteral("UserId"), m_config.userId);
    if (!deviceProfile.isEmpty()) {
        body.insert(QStringLiteral("DeviceProfile"), deviceProfile);
        const QJsonValue bitrate =
            deviceProfile.value(QStringLiteral("MaxStreamingBitrate"));
        if (bitrate.isDouble()) {
            body.insert(QStringLiteral("MaxStreamingBitrate"), bitrate);
        }
    }
    body.insert(QStringLiteral("IsPlayback"), true);
    body.insert(QStringLiteral("AutoOpenLiveStream"), true);
    body.insert(QStringLiteral("EnableDirectPlay"), true);
    body.insert(QStringLiteral("EnableDirectStream"), true);
    // Ordinary library items are never transcoded. The request-merge loop
    // below is the escape hatch: a caller may explicitly re-enable it
    // (used to isolate live TV).
    body.insert(QStringLiteral("EnableTranscoding"), false);
    for (auto it = request.begin(); it != request.end(); ++it) {
        if (!it.value().isNull() && !it.value().isUndefined()) {
            body.insert(it.key(), it.value());
        }
    }
    post(QStringLiteral("/Items/%1/PlaybackInfo").arg(itemId), body,
         std::move(callback));
}

QString EmbyApi::imageUrl(const QString& itemId, const QString& type,
                          const QString& tag, int maxWidth,
                          int maxHeight) const {
    QUrl url(QStringLiteral("%1/Items/%2/Images/%3")
                 .arg(m_config.serverUrl, itemId, type));
    QUrlQuery q;
    if (!tag.isEmpty()) q.addQueryItem(QStringLiteral("tag"), tag);
    if (maxWidth > 0) {
        q.addQueryItem(QStringLiteral("maxWidth"), QString::number(maxWidth));
    }
    if (maxHeight > 0) {
        q.addQueryItem(QStringLiteral("maxHeight"),
                       QString::number(maxHeight));
    }
    q.addQueryItem(QStringLiteral("quality"), QStringLiteral("90"));
    url.setQuery(q);
    return url.toString();
}

} // namespace seal
