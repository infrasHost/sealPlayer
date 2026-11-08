#include "emby_stream.h"

#include <QUrl>
#include <QUrlQuery>

namespace seal {

namespace {

// Effective default port for the schemes Emby uses. Normalising omitted
// ports makes "https://host" and "https://host:443" the same endpoint
// (QUrl::port() returns -1 when no port is written explicitly).
int defaultPortForScheme(const QString& scheme) {
    if (scheme == QLatin1String("http")) return 80;
    if (scheme == QLatin1String("https")) return 443;
    return -1;
}

// True when [targetUrl] points at the same Emby server as [serverUrl]:
// same http(s) scheme, same host (case-insensitive) and same effective
// port. Invalid URLs or URLs without a host never match, so no token is
// ever sent to such addresses (protocol §2.3).
bool isSameEmbyServer(const QString& serverUrl, const QString& targetUrl) {
    const QUrl server(serverUrl);
    const QUrl target(targetUrl);
    if (!server.isValid() || !target.isValid()) return false;
    const QString serverHost = server.host();
    const QString targetHost = target.host();
    if (serverHost.isEmpty() || targetHost.isEmpty()) return false;
    if (serverHost.compare(targetHost, Qt::CaseInsensitive) != 0) return false;
    const QString scheme = server.scheme().toLower();
    if (scheme.isEmpty() || scheme != target.scheme().toLower()) return false;
    const int defaultPort = defaultPortForScheme(scheme);
    if (defaultPort < 0) return false; // only http(s) carry the Emby token
    // QUrl::port(default) substitutes the scheme default when no port is
    // written, so an explicit default port and an omitted one compare equal.
    return server.port(defaultPort) == target.port(defaultPort);
}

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

bool EmbyStream::isExternalHttpSource(const QJsonObject& source) {
    const QString path = source.value(QStringLiteral("Path")).toString();
    return path.startsWith(QLatin1String("http://"), Qt::CaseInsensitive) ||
           path.startsWith(QLatin1String("https://"), Qt::CaseInsensitive);
}

QString EmbyStream::embyPrefixedUrl(const QString& urlOrPath) const {
    // Reference: "%1/emby%2" — serverUrl + "/emby" + DirectStreamUrl
    // (FUN_140186a90.c:104-111). The reference assumes a relative URL; some
    // servers return an absolute one, so insert the segment after the origin
    // instead of producing "host/embyhttps://..." garbage.
    const bool baseHasEmby =
        m_serverUrl.endsWith(QLatin1String("/emby"), Qt::CaseInsensitive);
    const bool absoluteUrl =
        urlOrPath.startsWith(QLatin1String("http://"), Qt::CaseInsensitive) ||
        urlOrPath.startsWith(QLatin1String("https://"), Qt::CaseInsensitive);
    if (absoluteUrl) {
        // A third-party absolute URL (CDN / tuner) is not behind the Emby
        // reverse proxy. The reference builds "%1/emby%2" from a same-server
        // relative path, so only same-origin URLs get the prefix.
        if (!isSameEmbyServer(m_serverUrl, urlOrPath)) {
            return urlOrPath;
        }
        const QUrl parsed(urlOrPath);
        const QString origin =
            parsed.scheme() + QLatin1String("://") + parsed.authority();
        if (origin.isEmpty() || origin == QLatin1String("://") ||
            !urlOrPath.startsWith(origin)) {
            return urlOrPath; // never corrupt an unparseable URL
        }
        QString rest = urlOrPath.mid(origin.size());
        if (baseHasEmby ||
            rest.startsWith(QLatin1String("/emby/"), Qt::CaseInsensitive) ||
            rest.compare(QLatin1String("/emby"), Qt::CaseInsensitive) == 0) {
            return urlOrPath;
        }
        if (!rest.startsWith(QLatin1Char('/'))) {
            rest.prepend(QLatin1Char('/'));
        }
        return origin + QLatin1String("/emby") + rest;
    }
    QString path = urlOrPath;
    if (!path.startsWith(QLatin1Char('/'))) path.prepend(QLatin1Char('/'));
    return m_serverUrl +
           (baseHasEmby ? QString() : QStringLiteral("/emby")) + path;
}

QString EmbyStream::buildPlaybackUrl(const QString& itemId,
                                     const QJsonObject& source,
                                     QString* playMethodOut,
                                     const PlaybackUrlPolicy& policy) const {
    const bool directPlay =
        source.value(QStringLiteral("SupportsDirectPlay")).toBool(false);
    const bool directStream =
        source.value(QStringLiteral("SupportsDirectStream")).toBool(false);
    const QString directStreamUrl =
        source.value(QStringLiteral("DirectStreamUrl")).toString();
    const bool strm = isStrmSource(source);
    const bool externalHttp = isExternalHttpSource(source);
    const auto setPlayMethod = [playMethodOut, directPlay](bool forceDirect) {
        if (playMethodOut != nullptr) {
            *playMethodOut = (directPlay || forceDirect)
                                 ? QStringLiteral("DirectPlay")
                                 : QStringLiteral("DirectStream");
        }
    };

    // 1. A live-TV channel: the direct link is the tuner / IPTV stream, the
    //    server endpoint is the live stream file it opened for the channel.
    if (policy.liveChannel) {
        setPlayMethod(false);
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

    // 2. The reference returns an external http(s) MediaSource.Path verbatim
    //    when its non-live direct-link switch is on (FUN_140186a90.c:43-62).
    if (externalHttp && policy.strmDirectLink) {
        setPlayMethod(false);
        return source.value(QStringLiteral("Path")).toString();
    }

    // 3. A `.strm` source follows its DirectStreamUrl only when the user
    //    asked for the direct link; otherwise the server proxies it. This is
    //    unchanged from the existing product behaviour.
    if (strm && policy.strmDirectLink && !directStreamUrl.isEmpty()) {
        setPlayMethod(false);
        return withApiKey(directStreamUrl, source);
    }

    // 4. Ordinary library item with a DirectStreamUrl: prefix it with the
    //    reference's /emby reverse-proxy segment. Previously this URL was
    //    used verbatim, landing on the non-official
    //    /videos/{id}/original.{container} endpoint without Static=true,
    //    which left mpv stuck in paused-for-cache for some mp4 files.
    // An http(s) Path with the direct-link switch OFF still falls through
    // here: the reference's bVar3 is false in that case, so it uses the
    // server URL (FUN_140186a90.c:77-78).
    if (!strm && !directStreamUrl.isEmpty()) {
        setPlayMethod(false);
        return withApiKey(embyPrefixedUrl(directStreamUrl), source);
    }

    // 5. No usable DirectStreamUrl (or a proxied `.strm`): self-build the
    //    official Static=true original-file URL. Never transcode.
    const QString container =
        source.value(QStringLiteral("Container")).toString(
            QStringLiteral("mp4"));
    // Keep the previous playMethod reporting: a source that grants no direct
    // path only counts as DirectPlay when the never-transcode fallback forces
    // a Static URL; otherwise it stays DirectStream as before.
    setPlayMethod(policy.forceDirectPlay && !directPlay && !directStream);
    // The container of a `.strm` source is not a real container; the server
    // route without an extension is the one that works for it.
    const QString base =
        container.toLower() == QLatin1String("strm")
            ? QStringLiteral("%1/Videos/%2/stream").arg(m_serverUrl, itemId)
            : QStringLiteral("%1/Videos/%2/stream.%3")
                  .arg(m_serverUrl, itemId, container);
    QVector<QPair<QString, QString>> params{
        {QStringLiteral("Static"), QStringLiteral("true")},
        {QStringLiteral("MediaSourceId"),
         source.value(QStringLiteral("Id")).toString()},
        {QStringLiteral("api_key"), m_accessToken},
        {QStringLiteral("DeviceId"), m_deviceId},
    };
    // ETag is part of the reference's Static URL template (Tag=%7). The
    // shell's MediaSourceInfo model must carry it for this to be non-empty.
    const QString etag = source.value(QStringLiteral("ETag")).toString();
    if (!etag.isEmpty()) {
        params.append({QStringLiteral("Tag"), etag});
    }
    // The shell-built stream URL already carries these; keep them on the
    // player's self-built branch too (PlaySessionId / StartTimeTicks).
    if (!policy.playSessionId.isEmpty()) {
        params.append(
            {QStringLiteral("PlaySessionId"), policy.playSessionId});
    }
    if (policy.startSeconds > 0.0) {
        params.append(
            {QStringLiteral("StartTimeTicks"),
             QString::number(static_cast<qint64>(policy.startSeconds *
                                                 10000000.0))});
    }
    return appendQuery(base, params);
}

QString EmbyStream::withApiKey(const QString& url,
                                const QJsonObject& source) const {
    QString out = absolute(url);
    if (!source.value(QStringLiteral("AddApiKeyToDirectStreamUrl"))
             .toBool(false)) {
        return out;
    }
    // Some servers already embed a key in the direct URL; never duplicate it.
    if (QUrlQuery(QUrl(out)).hasQueryItem(QStringLiteral("api_key"))) {
        return out;
    }
    // Protocol §2.3: a third-party absolute DirectStreamUrl must NOT receive
    // the Emby access token. Only append it for URLs that point back at the
    // Emby server (same scheme, host and effective port).
    if (!isSameEmbyServer(m_serverUrl, out)) {
        return out;
    }
    return appendQuery(out, {{QStringLiteral("api_key"), m_accessToken}});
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
    // Only the Emby server itself may see the access token. A direct link
    // (.strm / live TV) can point at a third-party CDN or tuner, and an
    // invalid / host-less URL must not leak it either. The port comparison is
    // normalised by scheme so an omitted default port is not treated as a
    // different endpoint.
    if (!isSameEmbyServer(m_serverUrl, url)) {
        return QString();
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
