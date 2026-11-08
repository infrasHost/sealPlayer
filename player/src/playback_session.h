#pragma once

#include <QElapsedTimer>
#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QString>

#include "emby_stream.h"
#include "playback_contract.h"
#include "shell_reporter.h"
#include "startup_data.h"

#include <memory>
// Full definitions required: these are exposed via Q_PROPERTY, so moc must see
// the complete types when registering the pointer meta-types.
#include "danmaku_manager.h"
#include "online_subtitle_manager.h"
#include "playlist_model.h"
#include "skip_controller.h"
#include "subtitle_style_controller.h"
#include "track_controller.h"

namespace seal {

class EmbyApi;
class MpvPlayer;

/// Coordinates playback: it holds the decrypted startup data, the resolved
/// stream URL, and (once QML has instantiated the MpvPlayer FBO item) wires up
/// options, the reporter script, and the TrackController, then loads the file.
///
/// It also owns the in-player playlist: sibling episodes shipped in the payload
/// (refreshed from the server when possible), previous / next switching and
/// auto-advance at end of file. Switching negotiates a new PlaybackInfo with
/// Emby directly and tells the shell via an `item-changed` stdout event so the
/// shell can re-point its progress reporting (docs/protocol.md §3.2).
///
/// main.cpp constructs this from the StartupData and exposes it to QML as the
/// `session` context property. Main.qml instantiates an MpvPlayer and calls
/// `session.attachPlayer(player)` from Component.onCompleted — the player must
/// live inside the QML scene graph to render, so it cannot be created in C++.
class PlaybackSession : public QObject {
    Q_OBJECT
    // Not a QML_ELEMENT: exposed to QML only as the `session` context property,
    // never instantiated in QML. (QML_UNCREATABLE here tripped MSVC C2737.)
    Q_PROPERTY(QString playMethod READ playMethod NOTIFY itemChanged)
    Q_PROPERTY(QString mediaTitle READ mediaTitle NOTIFY itemChanged)
    Q_PROPERTY(QString seriesName READ seriesName NOTIFY itemChanged)
    Q_PROPERTY(QString episodeTitle READ episodeTitle NOTIFY itemChanged)
    Q_PROPERTY(double startSeconds READ startSeconds CONSTANT)
    Q_PROPERTY(bool startFullscreen READ startFullscreen CONSTANT)
    Q_PROPERTY(int seekForwardSeconds READ seekForwardSeconds CONSTANT)
    Q_PROPERTY(int seekBackwardSeconds READ seekBackwardSeconds CONSTANT)
    Q_PROPERTY(double holdSpeed READ holdSpeed CONSTANT)
    Q_PROPERTY(int subtitleFontSize READ subtitleFontSize CONSTANT)
    Q_PROPERTY(seal::TrackController* tracks READ tracks NOTIFY tracksChanged)
    Q_PROPERTY(seal::PlaylistModel* playlist READ playlist CONSTANT)
    Q_PROPERTY(seal::SubtitleStyleController* subtitleStyle READ subtitleStyle NOTIFY tracksChanged)
    Q_PROPERTY(seal::SkipController* skip READ skip NOTIFY tracksChanged)
    Q_PROPERTY(seal::OnlineSubtitleManager* onlineSubtitles READ onlineSubtitles NOTIFY tracksChanged)
    /// Danmaku (bullet comments): the manager owns the comment list, the
    /// player draws it over the video.
    Q_PROPERTY(seal::DanmakuManager* danmaku READ danmaku NOTIFY tracksChanged)
    /// Default keyword for the online subtitle search (series + SxxEyy).
    Q_PROPERTY(QString subtitleSearchKeyword READ subtitleSearchKeyword NOTIFY itemChanged)
    /// Series name of the playing item (dandanplay search).
    Q_PROPERTY(QString danmakuSearchKeyword READ danmakuSearchKeyword NOTIFY itemChanged)
    /// Media file name of the playing item (dandanplay file match).
    Q_PROPERTY(QString danmakuFileName READ danmakuFileName NOTIFY itemChanged)
    // Last remembered placement {x, y, width, height, maximized} (width 0 = none).
    Q_PROPERTY(QVariantMap windowGeometry READ windowGeometry CONSTANT)
    // Volume ceiling in percent (mpv volume-max).
    Q_PROPERTY(int volumeMax READ volumeMax CONSTANT)
    // Shell accent colour (#AARRGGBB), empty when not provided.
    Q_PROPERTY(QString accentColor READ accentColor CONSTANT)
    // Versions (MediaSources) of the current item as [{id, title, detail}].
    Q_PROPERTY(QVariantList sources READ sources NOTIFY sourcesChanged)
    Q_PROPERTY(QString currentSourceId READ currentSourceId NOTIFY itemChanged)
    // Server routes `[{id, name, url}]` (main first); empty = not switchable.
    Q_PROPERTY(QVariantList serverRoutes READ serverRoutes CONSTANT)
    Q_PROPERTY(QString currentRouteId READ currentRouteId NOTIFY routeChanged)
    // Emby chapters of the current item as [{name, seconds}] (excludes intro /
    // credits marker pseudo-chapters).
    Q_PROPERTY(QVariantList chapters READ chapters NOTIFY itemChanged)
    // True while a PlaybackInfo negotiation for a switch is in flight.
    Q_PROPERTY(bool switching READ switching NOTIFY switchingChanged)
    // Non-empty when the last switch / reload failed; cleared on next success.
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)
    // Dynamic range of the playing video: "SDR" / "HDR" / "Dolby Vision" /
    // "Unknown". Drives the rendering policy (HDR passthrough, DoVi colours).
    Q_PROPERTY(QString videoDisplayKind READ videoDisplayKind NOTIFY itemChanged)
    // Currently active decoder: "HW" (hardware) or "SW" (software). The
    // control bar shows it as text and lets the user flip it at runtime.
    Q_PROPERTY(QString decodeMode READ decodeMode NOTIFY decodeModeChanged)

public:
    /// [startup] is the validated payload. The session owns the single stdout
    /// writer; main() installs it on MpvPlayer before the QML engine loads.
    PlaybackSession(StartupData startup, QObject* parent = nullptr);

    /// Non-owning access for MpvPlayer::setPendingShellReporter().
    ShellReporter* reporter() const { return m_reporter.get(); }

    /// Whether URL resolution succeeded. If false, [errorMessage] explains why
    /// and the process should exit non-zero.
    bool isValid() const { return m_valid; }
    const QString& errorMessage() const { return m_error; }

    QString playMethod() const { return m_playMethod; }
    QString mediaTitle() const;
    QString seriesName() const;
    QString episodeTitle() const;
    double startSeconds() const { return m_startSeconds; }
    bool startFullscreen() const { return m_startFullscreen; }
    int seekForwardSeconds() const { return m_seekForwardSeconds; }
    int seekBackwardSeconds() const { return m_seekBackwardSeconds; }
    double holdSpeed() const { return m_holdSpeed; }
    int subtitleFontSize() const { return m_subtitleFontSize; }
    TrackController* tracks() const { return m_tracks; }
    PlaylistModel* playlist() const { return m_playlist; }
    SubtitleStyleController* subtitleStyle() const { return m_subtitleStyle; }
    SkipController* skip() const { return m_skip; }
    OnlineSubtitleManager* onlineSubtitles() const { return m_onlineSubtitles; }
    DanmakuManager* danmaku() const { return m_danmaku; }
    QString subtitleSearchKeyword() const;
    QString danmakuSearchKeyword() const;
    QString danmakuFileName() const;
    QString videoDisplayKind() const;
    QVariantMap windowGeometry() const;
    int volumeMax() const { return m_volumeMax; }
    QString accentColor() const {
        return m_startup.playbackOptions.value(QStringLiteral("accentColor"))
            .toString();
    }

    /// Window placement changed; forwarded to the shell as `window-changed`.
    Q_INVOKABLE void reportWindow(int x, int y, int width, int height,
                                  bool maximized);
    QVariantList sources() const;
    QString currentSourceId() const { return m_sourceId; }
    QVariantList serverRoutes() const;
    QString currentRouteId() const { return m_routeId; }
    QVariantList chapters() const;
    bool switching() const { return m_switching; }
    QString lastError() const { return m_lastError; }
    /// "HW" while mpv uses a hardware decoder, "SW" for software decoding.
    QString decodeMode() const;

    /// Called from QML once the MpvPlayer item exists. Applies options, injects
    /// the reporter, builds the TrackController, loads the file, and arranges
    /// track defaults to apply on file-loaded.
    Q_INVOKABLE void attachPlayer(seal::MpvPlayer* player);

    /// Set the request headers for the current URL (the token is only sent to
    /// the Emby server).
    void applyAuthHeader();

    /// Playlist navigation. No-ops when there is no such item.
    Q_INVOKABLE void playNext();
    Q_INVOKABLE void playPrevious();
    Q_INVOKABLE void playPlaylistIndex(int index);

    /// Switch the current item to another of its versions (row of `sources`),
    /// resuming at the current position.
    Q_INVOKABLE void switchSource(int index);
    /// Re-negotiate the current item through another server route (index into
    /// [serverRoutes]) at the current position; announces `route-changed`.
    Q_INVOKABLE void switchRoute(int index);

    /// Jump to the previous / next Emby chapter; falls back to the container's
    /// own chapters when the item has none.
    Q_INVOKABLE void seekPreviousChapter();
    Q_INVOKABLE void seekNextChapter();

    /// Re-open the current stream at the current position (network hiccups).
    Q_INVOKABLE void reload();

    /// Flip the HW/SW decoder override for this playback session. Pure DV
    /// sources start in software only when doviSoftwareDecode is enabled;
    /// everything else starts on hardware decoding. The user's choice is kept
    /// across episode/version switches within the same player process.
    Q_INVOKABLE void toggleDecodeMode();

    /// Load a local dandanplay XML file when the player starts (--danmakuFile).
    void setDanmakuFile(const QString& path) { m_danmakuFile = path; }

signals:
    void tracksChanged();
    void itemChanged();
    void sourcesChanged();
    void routeChanged();
    void switchingChanged();
    void lastErrorChanged();
    void decodeModeChanged();

private:
    /// No override: use the content-driven default (pure DV -> software,
    /// everything else -> the user's hardwareDecode setting).
    enum class DecodeOverride { None, Hardware, Software };
    void applyDecodeMode();
    QString defaultHwdec() const;

    void setupApi();
    void refreshEpisodes();
    void onEndFile(int reason, int error);
    void switchToItem(const QJsonObject& item);
    /// POST PlaybackInfo for [item] (optionally pinned to [mediaSourceId]) and
    /// start playing the negotiated source at [startSeconds]. When
    /// [routeUrl] is non-empty this is a server-route switch: the route is
    /// only committed (and route-changed emitted) after PlaybackInfo
    /// succeeds, so it is always paired with the following item-changed
    /// (docs/protocol.md §2.3); on failure the API base is rolled back.
    void negotiate(const QJsonObject& item, const QString& mediaSourceId,
                   double startSeconds, const QString& routeId = QString(),
                   const QString& routeUrl = QString());
    void beginItem(const QJsonObject& item, const QJsonObject& source,
                   const QString& playSessionId, double startSeconds,
                   const InitialTrackSelection& selection, bool announce);
    void setSwitching(bool switching);
    void setLastError(const QString& error);
    /// Collect the shared, redacted context for a `playback-error` line
    /// (URL / source / render policy / video metadata). Pure observation.
    PlaybackError makePlaybackError() const;
    /// Redact once more and write one `playback-error` line to stdout.
    void emitPlaybackError(const PlaybackError& error);
    /// Report (but never change) a load that produced no first frame in time.
    /// Uses the load clock as a generation guard, so a newer loadFile() makes
    /// an older timeout harmless.
    void armLoadWatchdog();
    void loadCurrent(double startSeconds);
    /// Playback had started and then waited for data for kLoadWatchdogMs.
    void reportStall();

    StartupData m_startup;
    std::unique_ptr<ShellReporter> m_reporter;
    EmbyStream m_stream;
    EmbyApi* m_api = nullptr;

    // Current item (Emby BaseItemDto JSON; the initial one is synthesized from
    // the payload's ItemId / Title when no Episodes entry matches).
    QJsonObject m_item;
    QJsonArray m_sources; // all MediaSources of m_item (PlaybackInfo result)
    QJsonObject m_source;
    QString m_sourceId;
    QString m_routeId;
    QString m_url;
    QString m_playMethod;

    /// Whether a `.strm` item or a live-TV channel is played through its
    /// direct URL (reference: strm直链播放 / 电视直播直链播放).
    PlaybackUrlPolicy m_urlPolicy;
    double m_startSeconds = 0.0;
    InitialTrackSelection m_pendingTracks;

    bool m_startFullscreen = false;
    int m_seekForwardSeconds = 10;
    int m_seekBackwardSeconds = 10;
    double m_holdSpeed = 2.0;
    int m_subtitleFontSize = 40;
    int m_volumeMax = 150;
    bool m_valid = false;
    int m_lastReportedVolume = -1;
    QString m_error;

    bool m_switching = false;
    QString m_lastError;
    DecodeOverride m_decodeOverride = DecodeOverride::None;
    /// hwdec value actually applied to mpv; keeps UI and diagnostics in sync.
    QString m_hwdec = QStringLiteral("auto-safe");
    int m_loadFailures = 0;
    /// Started immediately before each loadfile; used for elapsed_ms in the
    /// structured diagnostics (and by the load watchdog).
    QElapsedTimer m_loadTimer;
    // Position at the last loadCurrent(), and whether playback has since
    // advanced past it. Once it has, a later paused-for-cache is a mid-play
    // stall (stall_timeout), not a load that never started.
    double m_loadStartSeconds = 0.0;
    bool m_playbackStarted = false;
    QTimer* m_stallTimer = nullptr;
    bool m_stallReported = false;

    MpvPlayer* m_player = nullptr;
    TrackController* m_tracks = nullptr;
    PlaylistModel* m_playlist = nullptr;
    SubtitleStyleController* m_subtitleStyle = nullptr;
    SkipController* m_skip = nullptr;
    OnlineSubtitleManager* m_onlineSubtitles = nullptr;
    DanmakuManager* m_danmaku = nullptr;
    QString m_danmakuFile;
};

} // namespace seal
