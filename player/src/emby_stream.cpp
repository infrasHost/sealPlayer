#include "emby_stream.h"

#include <QUrl>

namespace seal {

namespace {

QString trackLabel(const QJsonObject& s) {
    const QString display = s.value(QStringLiteral("DisplayTitle")).toString();
    if (!display.isEmpty()) return display;
    const QString title = s.value(QStringLiteral("Title")).toString();
    if (!title.isEmpty()) return title;
    QStringList parts;
    const QString lang = s.value(QStringLiteral("Language")).toString();
    const QString codec = s.value(QStringLiteral("Codec")).toString();
    if (!lang.isEmpty()) parts << lang;
    if (!codec.isEmpty()) parts << codec.toUpper();
    if (parts.isEmpty()) {
        return QStringLiteral("Track %1")
            .arg(s.value(QStringLiteral("Index")).toInt(-1));
    }
    return parts.join(QStringLiteral(" · "));
}

TrackInfo trackFromStream(const QJsonObject& s) {
    TrackInfo t;
    t.index = s.value(QStringLiteral("Index")).toInt(-1);
    t.label = trackLabel(s);
    t.language = s.value(QStringLiteral("Language")).toString();
    t.codec = s.value(QStringLiteral("Codec")).toString();
    t.isDefault = s.value(QStringLiteral("IsDefault")).toBool(false);
    t.isForced = s.value(QStringLiteral("IsForced")).toBool(false);
    t.isExternal = s.value(QStringLiteral("IsExternal")).toBool(false);
    t.deliveryMethod = s.value(QStringLiteral("DeliveryMethod")).toString();
    t.deliveryUrl = s.value(QStringLiteral("DeliveryUrl")).toString();
    return t;
}

} // namespace

EmbyStream::EmbyStream(QString serverUrl, QString accessToken, QString deviceId)
    : m_serverUrl(std::move(serverUrl)),
      m_accessToken(std::move(accessToken)),
      m_deviceId(std::move(deviceId)) {
    setServerUrl(m_serverUrl);
}

void EmbyStream::setServerUrl(const QString& serverUrl) {
    m_serverUrl = serverUrl.trimmed();
    while (m_serverUrl.endsWith(QLatin1Char('/'))) {
        m_serverUrl.chop(1);
    }
}

QJsonObject EmbyStream::pickSource(const QJsonArray& sources,
                                   const QString& mediaSourceId) {
    if (sources.isEmpty()) return {};
    for (const QJsonValue& v : sources) {
        const QJsonObject o = v.toObject();
        if (o.value(QStringLiteral("Id")).toString() == mediaSourceId) {
            return o;
        }
    }
    return sources.first().toObject();
}

bool EmbyStream::isStrmSource(const QJsonObject& source) {
    if (source.value(QStringLiteral("Container")).toString().toLower() ==
        QLatin1String("strm")) {
        return true;
    }
    return source.value(QStringLiteral("Path")).toString().toLower().endsWith(
        QLatin1String(".strm"));
}

QString EmbyStream::buildPlaybackUrl(const QString& itemId,
                                     const QJsonObject& source,
                                     QString* playMethodOut,
                                     const PlaybackUrlPolicy& policy) const {
    const bool directPlay =
        source.value(QStringLiteral("SupportsDirectPlay")).toBool(false);
    const bool directStream =
        source.value(QStringLiteral("SupportsDirectStream")).toBool(false);

    // 1. Server gave us a ready transcoding url and no direct option → transcode.
    const QString transcodingUrl =
        source.value(QStringLiteral("TranscodingUrl")).toString();
    if (!directPlay && !directStream && !transcodingUrl.isEmpty()) {
        if (playMethodOut) *playMethodOut = QStringLiteral("Transcode");
        return absolute(transcodingUrl);
    }

    const QString directStreamUrl =
        source.value(QStringLiteral("DirectStreamUrl")).toString();
    const bool strm = isStrmSource(source);

    // 2. A live-TV channel: the direct link is the tuner / IPTV stream, the
    //    server endpoint is the live stream file it opened for the channel.
    if (policy.liveChannel) {
        if (playMethodOut) {
            *playMethodOut = directPlay ? QStringLiteral("DirectPlay")
                                        : QStringLiteral("DirectStream");
        }
        if (policy.tvChannelDirectLink && !directStreamUrl.isEmpty()) {
            return withApiKey(directStreamUrl, source);
        }
        const QString liveStreamId =
            source.value(QStringLiteral("LiveStreamId")).toString();
        const QString container =
            source.value(QStringLiteral("Container")).toString(
                QStringLiteral("ts")).toLower();
        const QString base =
            liveStreamId.isEmpty()
                ? QStringLiteral("%1/LiveTv/Channels/%2/stream")
                      .arg(m_serverUrl, itemId)
                : QStringLiteral("%1/LiveTv/LiveStreamFiles/%2/stream.%3")
                      .arg(m_serverUrl, liveStreamId, container);
        return appendQuery(
            base,
            {
                {QStringLiteral("api_key"), m_accessToken},
                {QStringLiteral("DeviceId"), m_deviceId},
                {QStringLiteral("MediaSourceId"),
                 source.value(QStringLiteral("Id")).toString()},
            });
    }

    // 3. Server gave us a direct-stream url → use it verbatim (+token if asked).
    //    A `.strm` source only follows it when the user asked for the direct
    //    link (reference: strm直链播放); otherwise the server proxies it.
    const bool followDirect =
        !directStreamUrl.isEmpty() && (!strm || policy.strmDirectLink);
    if (followDirect) {
        if (playMethodOut) {
            *playMethodOut = directPlay ? QStringLiteral("DirectPlay")
                                        : QStringLiteral("DirectStream");
        }
        return withApiKey(directStreamUrl, source);
    }

    // 4. Build /Videos/{id}/stream.{container}. Static=true is DirectPlay.
    const QString container =
        source.value(QStringLiteral("Container")).toString(
            QStringLiteral("mp4"));
    const bool isStatic = directPlay;
    if (playMethodOut) {
        *playMethodOut = directPlay ? QStringLiteral("DirectPlay")
                                    : QStringLiteral("DirectStream");
    }
    // The container of a `.strm` source is not a real container; the server
    // route without an extension is the one that works for it.
    const QString base =
        container.toLower() == QLatin1String("strm")
            ? QStringLiteral("%1/Videos/%2/stream").arg(m_serverUrl, itemId)
            : QStringLiteral("%1/Videos/%2/stream.%3")
                  .arg(m_serverUrl, itemId, container);
    return appendQuery(
        base,
        {
            {QStringLiteral("Static"),
             isStatic ? QStringLiteral("true") : QStringLiteral("false")},
            {QStringLiteral("MediaSourceId"),
             source.value(QStringLiteral("Id")).toString()},
            {QStringLiteral("api_key"), m_accessToken},
            {QStringLiteral("DeviceId"), m_deviceId},
        });
}

QString EmbyStream::withApiKey(const QString& url,
                                const QJsonObject& source) const {
    QString out = absolute(url);
    if (source.value(QStringLiteral("AddApiKeyToDirectStreamUrl"))
            .toBool(false)) {
        out = appendQuery(out, {{QStringLiteral("api_key"), m_accessToken}});
    }
    return out;
}

QString EmbyStream::buildSubtitleUrl(const QString& itemId,
                                     const QString& mediaSourceId,
                                     const TrackInfo& sub) const {
    if (!sub.deliveryUrl.isEmpty()) {
        return absolute(sub.deliveryUrl);
    }
    const QString fmt = sub.codec.isEmpty() ? QStringLiteral("srt") : sub.codec;
    return appendQuery(
        QStringLiteral("%1/Videos/%2/%3/Subtitles/%4/Stream.%5")
            .arg(m_serverUrl, itemId, mediaSourceId)
            .arg(sub.index)
            .arg(fmt),
        {{QStringLiteral("api_key"), m_accessToken}});
}

QVector<TrackInfo> EmbyStream::audioTracks(const QJsonObject& source) {
    QVector<TrackInfo> out;
    const QJsonArray streams =
        source.value(QStringLiteral("MediaStreams")).toArray();
    for (const QJsonValue& v : streams) {
        const QJsonObject s = v.toObject();
        if (s.value(QStringLiteral("Type")).toString() ==
            QStringLiteral("Audio")) {
            out.push_back(trackFromStream(s));
        }
    }
    return out;
}

QVector<TrackInfo> EmbyStream::subtitleTracks(const QJsonObject& source) {
    QVector<TrackInfo> out;
    const QJsonArray streams =
        source.value(QStringLiteral("MediaStreams")).toArray();
    for (const QJsonValue& v : streams) {
        const QJsonObject s = v.toObject();
        if (s.value(QStringLiteral("Type")).toString() ==
            QStringLiteral("Subtitle")) {
            out.push_back(trackFromStream(s));
        }
    }
    return out;
}

QString EmbyStream::httpHeaderFields() const {
    // mpv's http-header-fields takes a comma-separated list; a single header is
    // enough for Emby direct streams.
    return QStringLiteral("X-Emby-Token: %1").arg(m_accessToken);
}

QString EmbyStream::httpHeaderFieldsFor(const QString& url) const {
    const QUrl target(url);
    if (target.isValid() && !target.host().isEmpty()) {
        const QUrl server(m_serverUrl);
        if (server.host().compare(target.host(), Qt::CaseInsensitive) != 0 ||
            server.port() != target.port()) {
            // Another host: the token stays with the Emby server.
            return QString();
        }
    }
    return httpHeaderFields();
}

QString EmbyStream::absolute(const QString& urlOrPath) const {
    if (urlOrPath.startsWith(QStringLiteral("http://")) ||
        urlOrPath.startsWith(QStringLiteral("https://"))) {
        return urlOrPath;
    }
    const QString path =
        urlOrPath.startsWith(QLatin1Char('/')) ? urlOrPath
                                               : QLatin1Char('/') + urlOrPath;
    return m_serverUrl + path;
}

QString EmbyStream::appendQuery(
    const QString& url, const QVector<QPair<QString, QString>>& params) {
    if (params.isEmpty()) return url;
    QString q;
    for (const auto& kv : params) {
        if (!q.isEmpty()) q += QLatin1Char('&');
        q += QString::fromUtf8(QUrl::toPercentEncoding(kv.first)) +
             QLatin1Char('=') +
             QString::fromUtf8(QUrl::toPercentEncoding(kv.second));
    }
    const QLatin1Char sep = url.contains(QLatin1Char('?')) ? QLatin1Char('&')
                                                           : QLatin1Char('?');
    return url + sep + q;
}

} // namespace seal
