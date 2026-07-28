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

    /// Absolute playback URL for [source]. Prefers a server-provided
    /// DirectStreamUrl / TranscodingUrl; otherwise builds
    /// /Videos/{itemId}/stream.{container}. [playMethodOut] receives
    /// "DirectPlay" | "DirectStream" | "Transcode".
    QString buildPlaybackUrl(const QString& itemId, const QJsonObject& source,
                             QString* playMethodOut) const;

    /// Absolute external-subtitle URL for a subtitle track.
    QString buildSubtitleUrl(const QString& itemId, const QString& mediaSourceId,
                             const TrackInfo& sub) const;

    /// Extract audio / subtitle tracks from a MediaSource's MediaStreams.
    static QVector<TrackInfo> audioTracks(const QJsonObject& source);
    static QVector<TrackInfo> subtitleTracks(const QJsonObject& source);

    /// HTTP headers libmpv should send (Emby auth) as a mpv option string,
    /// e.g. `X-Emby-Token: <token>`.
    QString httpHeaderFields() const;

    const QString& serverUrl() const { return m_serverUrl; }
    const QString& accessToken() const { return m_accessToken; }

private:
    QString absolute(const QString& urlOrPath) const;
    static QString appendQuery(const QString& url,
                               const QVector<QPair<QString, QString>>& params);

    QString m_serverUrl;
    QString m_accessToken;
    QString m_deviceId;
};

} // namespace seal
