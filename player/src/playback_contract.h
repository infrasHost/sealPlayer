#pragma once

#include <QByteArray>
#include <QDateTime>
#include <QJsonArray>
#include <QJsonObject>
#include <QString>
#include <QVariant>
#include <QVector>
#include <QtGlobal>

namespace seal {

struct MpvOption {
    QString name;
    QVariant value;
};

/// Returns true when a custom option would override rendering, structured
/// network/authentication settings, script loading, or the player event
/// protocol. The Flutter shell applies the same policy; the native player
/// repeats it defensively because startup payloads are untrusted input.
bool isProtectedMpvOption(const QString& optionName);

/// Subtitle appearance as carried in playbackOptions (camelCase keys, see
/// docs/protocol.md §2.4). Defaults match the shell's SubtitleStyle.
struct SubtitleStyle {
    int fontSize = 40;
    int borderSize = 2;
    QString font;
    int position = 100;
    int shadowOffset = 0;
    double scale = 1.0;
    bool bold = false;
    QString assOverride = QStringLiteral("force");
    QString color = QStringLiteral("#FFFFFFFF");
    QString borderColor = QStringLiteral("#FF000000");
    QString shadowColor = QStringLiteral("#80000000");
    int secondaryPosition = 0;
    QString secondaryAssOverride = QStringLiteral("force");

    static SubtitleStyle fromOptions(const QJsonObject& options);
    /// playbackOptions-shaped object (what the shell persists).
    QJsonObject toOptions() const;
    /// The mpv option/property pairs that realise this style.
    QVector<MpvOption> toMpvOptions() const;
};

/// Normalise a sub-ass-override value; empty when not one of
/// no/yes/scale/force/strip.
QString normalizeAssOverride(const QString& value);

/// Maps structured playbackOptions and safe custom entries to mpv options.
/// The immutable vo=libmpv option is always first and can never be replaced by
/// custom input. [mediaSource] is the Emby MediaSource JSON of the item being
/// played; the rendering policy uses it to learn the video's dynamic range
/// (SDR / HDR / Dolby Vision). An empty object means "unknown".
QVector<MpvOption> buildPlaybackMpvOptions(const QJsonObject& options,
                                           const QJsonObject& mediaSource = QJsonObject());

/// True unless the user picked the "compatibility" renderer preset: video is
/// then drawn by vo=gpu-next (libplacebo, Direct3D 11) into a native child
/// window (`wid`), which is what applies Dolby Vision reshaping (Profile 5,
/// Profile 7 FEL). "compatibility" keeps the legacy OpenGL render API
/// (vo=libmpv, inside the Qt Quick scene). Fixed for the process lifetime.
bool usesNativeVideoOutput(const QJsonObject& options);

/// vo / gpu-context / gpu-api for the chosen video output. Single source for
/// the MpvPlayer constructor (pre-initialize) and buildPlaybackMpvOptions().
QVector<MpvOption> videoOutputMpvOptions(bool native);

/// RenderPreferences::fromOptions() adjusted for the video output in use
/// (the Dolby Vision software-decode workaround only applies to vo=libmpv).
struct RenderPreferences;
RenderPreferences renderPreferencesFor(const QJsonObject& options);

/// Number of embedded audio tracks when [mediaSource] should be played with
/// its audio read through a second connection to the same URL, else 0.
/// Only mp4 / m4v / mov qualify: their audio and video samples can sit many
/// MiB apart, which with one connection turns every interleave hop into a
/// new HTTP Range request (docs/troubleshooting.md, "交错 mp4"). A source
/// with an external audio stream does not qualify.
int splitAudioConnectionTrackCount(const QJsonObject& mediaSource);

/// User-facing text of a `stall_timeout` playback-error: playback had started
/// and then waited [seconds] for data at [positionSeconds].
QString stallTimeoutMessage(double positionSeconds, int seconds,
                            const QString& displayKind);

/// Path of the user-supplied mpv.conf that mpv should parse (reference:
/// 自定义 mpv.conf — the whole file is injected). Empty when the shell did
/// not provide one or the file does not exist.
QString mpvConfigIncludePath(const QJsonObject& options);

/// `<logDir>/yy-MM-dd_HH-mm-ss.log` — one mpv log file per launch (reference
/// naming); empty when [logDir] is empty.
QString mpvLogFilePath(const QString& logDir, const QDateTime& now);

struct IntroSkipRange {
    double startSeconds = -1.0;
    double endSeconds = -1.0;

    bool isValid() const;
    bool contains(double positionSeconds) const;
};

IntroSkipRange introSkipRangeFromOptions(const QJsonObject& options);

/// Intro / outro skip evaluation (pure; SkipController drives it).
enum class SkipMode { Off = 0, ShowButton = 1, AutoSkip = 2 };
enum class SkipState {
    None = 0,
    IntroButton,
    IntroCountdown,
    OutroButton,
    OutroCountdown,
};

/// Which overlay applies at [position]. Ranges are seconds, -1 when absent.
/// [outroStart] is either an absolute position (server CreditsStart) or, for a
/// manual "N seconds from the end" setting, encoded as -(N + 1) and resolved
/// against [duration]. Handled flags suppress a segment already skipped or
/// dismissed.
SkipState evaluateSkipState(double position, double duration,
                            double introStart, double introEnd,
                            double outroStart, SkipMode mode,
                            bool introHandled, bool outroHandled);
/// Intro range from an item's Emby chapter markers (MarkerType IntroStart /
/// IntroEnd). Invalid range when the item has no such markers.
IntroSkipRange introSkipRangeFromItem(const QJsonObject& item);
bool shouldSkipIntro(const IntroSkipRange& range, double positionSeconds,
                     bool alreadySkipped);

struct InitialTrackSelection {
    int audioStreamIndex = -1;
    int subtitleStreamIndex = -1;
    int secondarySubtitleStreamIndex = -1;
};

InitialTrackSelection initialTrackSelection(const QJsonObject& mediaSource,
                                            const QJsonObject& options);

/// Single definition of the stdout line envelope: every writer goes through
/// this so the `HILLS_MPV_EVENT:` prefix, compact JSON and trailing newline
/// cannot drift apart. Kept pure (no IO) so the contract tests can lock its
/// bytes.
QByteArray wrapEvent(const QJsonObject& event);

/// Encodes one runtime track-change event using the stdout line protocol.
QByteArray trackEventLine(const QString& eventName, int embyIndex);

/// Identifiers of an item the player switched to on its own (next episode /
/// other version). The shell closes the previous Emby session and opens a new
/// one from these (docs/protocol.md §3.2 `item-changed`).
struct ItemChange {
    QString itemId;
    QString mediaSourceId;
    QString playSessionId;
    QString playMethod;
    qint64 runTimeTicks = 0;
    int audioStreamIndex = -1;
    int subtitleStreamIndex = -1;
};
QByteArray itemChangedEventLine(const ItemChange& change);

/// `settings-changed` line: playbackOptions keys the user edited in-player.
QByteArray settingsChangedEventLine(const QJsonObject& settings);

/// `route-changed` line: the player now talks to server route [routeId] at
/// [url]; the shell follows so browsing uses the same address.
QByteArray routeChangedEventLine(const QString& routeId, const QString& url);

// --- raw mpv lifecycle events ------------------------------------------------
// These were emitted by the retired Lua reporter until the ShellReporter
// consolidation (docs/protocol.md §3). The encoders are pure: mpv handles,
// event structs and mpv_error_string stay in MpvPlayer, which links libmpv;
// the contract test target deliberately does not.
//
// Field names, types and omission rules must match the Lua behaviour exactly:
// utils.format_json omits nil values, so `hasEntryId == false` and an empty
// `errorString` mean "do not insert the key" rather than "write -1 / null".

struct StartFileEvent {
    bool hasEntryId = false;
    qint64 entryId = 0;
    int playlistPos = -1;
};
QByteArray startFileEventLine(const StartFileEvent& event);

struct FileLoadedEvent {
    int playlistPos = -1;
    double timePos = 0.0;
    QString mediaTitle;
    QString path;
};
QByteArray fileLoadedEventLine(const FileLoadedEvent& event);

struct SeekEvent {
    int playlistPos = -1;
    double timePos = 0.0;
};
QByteArray seekEventLine(const SeekEvent& event);

struct EndFileEvent {
    bool hasEntryId = false;
    qint64 entryId = 0;
    int playlistPos = -1;
    /// mpv_end_file_reason value; mapped by endFileReasonString() below.
    int reasonCode = 0;
    /// Already human-readable (mpv_error_string in MpvPlayer). Empty = omit.
    QString errorString;
    double timePos = 0.0;
};
QByteArray endFileEventLine(const EndFileEvent& event);

struct TimePosEvent {
    int playlistPos = -1;
    double timePos = 0.0;
};
QByteArray timePosEventLine(const TimePosEvent& event);

struct PauseEvent {
    int playlistPos = -1;
    bool paused = false;
};
QByteArray pauseEventLine(const PauseEvent& event);

struct SpeedEvent {
    int playlistPos = -1;
    double speed = 1.0;
};
QByteArray speedEventLine(const SpeedEvent& event);

/// `window-changed` was hand-built inline in PlaybackSession::reportWindow;
/// this is the shared encoder. The width/height guard stays with the caller.
QByteArray windowChangedEventLine(int x, int y, int width, int height,
                                  bool maximized);

/// mpv_end_file_reason (int enum) -> the string the shell expects
/// (`eof` / `stop` / `quit` / `error` / `redirect`). player_events.dart uses
/// _asString and playback_reporter.dart compares it to "error", so writing
/// the numeric code would silently disable failed-stop reporting.
QString endFileReasonString(int mpvReasonCode);

/// Snapshot of the two mpv playlist position properties. `has*` distinguishes
/// "property unavailable" from a real value: the retired Lua reporter's
/// mp.get_property_number(name, default) only falls back on the former.
struct PlaylistPositions {
    bool hasPlaylistPos = false;
    qint64 playlistPos = -1;
    bool hasPlayingPos = false;
    qint64 playingPos = -1;
};

/// B group (file-loaded / seek / time-pos / pause / speed): `playlist-pos`
/// wins when it is a valid (>= 0) index, otherwise `playlist-playing-pos`,
/// otherwise -1. This is the retired Lua reporter's read_playlist_pos().
int playlistPosForEvent(const PlaylistPositions& positions);

/// A group (start-file / end-file): `playlist-playing-pos` wins whenever the
/// property exists (even when its value is -1), otherwise the B-group result.
/// This is `mp.get_property_number("playlist-playing-pos",
/// read_playlist_pos())` in the retired Lua reporter.
int playlistPosForBoundary(const PlaylistPositions& positions);

// --- diagnostics (docs/protocol.md §3.3) ------------------------------------

/// Structured, redacted description of a load that started, stalled or
/// failed. Plain data so the line builder stays pure and unit-testable; the
/// session fills in the values it owns and emits one line per occurrence.
/// `message` and `url` must never contain an access token — both are passed
/// through redactUrl() again when the line is built.
struct PlaybackError {
    QString stage;   // url-build / playback-info / load / buffer / end-file
    QString code;    // machine-readable, see protocol.md §3.3
    QString reason;  // mpv end-file reason when applicable
    QString mpvError;
    QString message; // redacted, user-facing
    int attempt = 0;
    int maxAttempts = 0;
    qint64 elapsedMs = 0;
    QString url;
    QString itemId;
    QString mediaSourceId;
    QString container;
    QString playMethod;
    QString displayKind;
    QString hwdec;
    bool doviSoftwareDecode = false;
    QJsonObject video;
    double timePos = 0.0;
    double duration = 0.0;
};

/// Replace secret query values (api_key / access_token / X-Emby-Token / ...)
/// with `***` and truncate session/device ids. Pure string handling: the path
/// is deliberately left byte-for-byte intact so the diagnostic log reflects
/// exactly what mpv was asked to open.
QString redactUrl(const QString& url);

/// Non-secret shape of a playback URL: host, path, query key names, and the
/// `Static` flag. Used to tell a DirectStreamUrl / remux apart from a forced
/// `Static=true` original-file URL.
QJsonObject urlSummary(const QString& url);

/// Snapshot of the first video stream plus `fields_present`, the list of
/// metadata keys that actually reached the player. A missing `DvProfile` here
/// means the shell's MediaStream model dropped it before building the payload.
QJsonObject videoDiagnostics(const QJsonObject& mediaSource);

/// One `playback-error` stdout line (HILLS_MPV_EVENT:<compact json>\n).
QByteArray playbackErrorEventLine(const PlaybackError& error);

// --- playlist / item helpers (Emby BaseItemDto JSON, PascalCase) -------------

/// Position of [current] in [items]: by Id first, then by
/// SeriesId + ParentIndexNumber + IndexNumber (same fallback as the reference
/// player, so a refreshed list still finds the playing episode). -1 if absent.
int playlistIndexOf(const QJsonArray& items, const QJsonObject& current);

/// "Series · S01E02 Name" for episodes, otherwise Name.
QString itemDisplayTitle(const QJsonObject& item);

/// "S1E2 · Name" line used by the playlist rows; Name for non-episodes.
QString playlistRowTitle(const QJsonObject& item);

/// Human-readable version label for a MediaSource: Name (or the file name of
/// Path), plus a detail line "1920×1080 · HEVC · HDR · 12.3 Mbps · 4.2 GB"
/// built from the video stream, Bitrate and Size (parts omitted when unknown).
struct MediaSourceLabel {
    QString title;
    QString detail;
};
MediaSourceLabel mediaSourceLabel(const QJsonObject& source);

/// The media source matching the first comma-separated keyword in [rules]
/// (matched case-insensitively against Name and Path), else the first source.
/// Mirrors PreparedPlayback._preferredSource in the shell.
QJsonObject preferredMediaSource(const QJsonArray& sources,
                                 const QString& rules);

/// Emby stream index of the preferred [type] ("Audio" / "Subtitle") stream:
/// language match (prefix either way) → [fallbackIndex] if present → IsDefault
/// → first. -1 when there is no such stream. Mirrors
/// PreparedPlayback._preferredTrack in the shell.
int preferredStreamIndex(const QJsonObject& mediaSource, const QString& type,
                         const QString& language, int fallbackIndex,
                         int excludeIndex = -1);

/// Track selection for an item the player negotiated itself. Audio / primary
/// subtitle follow the language preferences in playbackOptions; the
/// secondary subtitle uses the protocol's explicit
/// initialSecondarySubtitleStreamIndex and is kept distinct from the primary.
InitialTrackSelection preferredTrackSelection(const QJsonObject& mediaSource,
                                              const QJsonObject& options);

} // namespace seal
