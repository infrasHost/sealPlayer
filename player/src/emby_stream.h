#pragma once

#include <QJsonArray>
#include <QJsonObject>
#include <QString>
#include <QVector>

namespace seal {

/// A selectable track (audio or subtitle) surfaced to the UI.
struct TrackInfo {
    int index = -1;         // Emby MediaStream.Index
    QString label;          // DisplayTitle / Title / language·codec
    QString language;
    QString codec;
    bool isDefault = false;
    bool isForced = false;
    bool isExternal = false;
    // Subtitle delivery: "External" | "Embed" | "Encode" | "Hls" | ...
    QString deliveryMethod;
    QString deliveryUrl;    // server-provided (relative) url, if any
};

/// How the playback URL is chosen (reference: strm直链播放 / 电视直播直链播放).
struct PlaybackUrlPolicy {
    /// Follow the server-provided DirectStreamUrl of a `.strm` source instead
    /// of letting the server proxy the file.
    bool strmDirectLink = false;
    /// Follow the DirectStreamUrl of a live-TV channel instead of the
    /// server's channel stream endpoint.
    bool tvChannelDirectLink = false;
    /// The item is a live-TV channel (Emby "TvChannel").
    bool liveChannel = false;
    /// Ordinary library item: never transcode. When the server offers no
    /// direct path, force a Static=true original-file URL and never fall back
    /// to a TranscodingUrl. Live TV keeps this false (unchanged behaviour).
    bool forceDirectPlay = false;
    /// PlaySessionId / start offset appended to the self-built Static URL.
    QString playSessionId;
    double startSeconds = 0.0;
};

/// Builds Emby stream / subtitle URLs from the chosen MediaSource.
///
/// Mirrors the Dart-side EmbyClient URL builders so both processes produce the
/// same URLs. All Emby JSON keys are PascalCase.
class EmbyStream {
public:
    EmbyStream(QString serverUrl, QString accessToken, QString deviceId);

    /// Pick the MediaSource matching [mediaSourceId] from the array, or the
    /// first entry if not found. Returns an empty object if the array is empty.
    static QJsonObject pickSource(const QJsonArray& sources,
                                  const QString& mediaSourceId);

    /// Absolute playback URL for [source]. Never transcodes: it uses a
    /// server-provided DirectStreamUrl, or builds
    /// /Videos/{itemId}/stream.{container} with Static=true (original bytes,
    /// DirectPlay). A TranscodingUrl is always ignored. When
    /// [policy.forceDirectPlay] is set and no direct path is available, the
    /// Static=true original-file URL is forced. [playMethodOut] receives
    /// "DirectPlay" | "DirectStream"; live TV keeps its dedicated URL branch.
    ///
    /// [policy] decides whether a `.strm` source or a live-TV channel is
    /// played through its direct URL.
    QString buildPlaybackUrl(const QString& itemId, const QJsonObject& source,
                             QString* playMethodOut,
                             const PlaybackUrlPolicy& policy = {}) const;

    /// True for a `.strm` source: the server file only points at another
    /// media URL.
    static bool isStrmSource(const QJsonObject& source);

    /// Absolute external-subtitle URL for a subtitle track.
    QString buildSubtitleUrl(const QString& itemId, const QString& mediaSourceId,
                             const TrackInfo& sub) const;

    /// Extract audio / subtitle tracks from a MediaSource's MediaStreams.
    static QVector<TrackInfo> audioTracks(const QJsonObject& source);
    static QVector<TrackInfo> subtitleTracks(const QJsonObject& source);

    /// HTTP headers libmpv should send (Emby auth) as a mpv option string,
    /// e.g. `X-Emby-Token: <token>`.
    QString httpHeaderFields() const;

    /// The same, but only for URLs that point at the Emby server. A direct
    /// link (a `.strm` file or a live-TV channel) can point at a third-party
    /// CDN or tuner, which must not see the access token: for those the
    /// result is empty and no header is sent.
    QString httpHeaderFieldsFor(const QString& url) const;

    const QString& serverUrl() const { return m_serverUrl; }
    /// Re-point every URL builder at another base (server route switch).
    void setServerUrl(const QString& serverUrl);
    const QString& accessToken() const { return m_accessToken; }

private:
    QString absolute(const QString& urlOrPath) const;
    /// Absolute [url]; the token is appended only when the source asks for it
    /// AND the URL points back at the Emby server (a third-party direct link
    /// never receives api_key, protocol §2.3). No key is added when the URL
    /// already carries one.
    QString withApiKey(const QString& url, const QJsonObject& source) const;
    static QString appendQuery(const QString& url,
                               const QVector<QPair<QString, QString>>& params);

    QString m_serverUrl;
    QString m_accessToken;
    QString m_deviceId;
};

} // namespace seal
