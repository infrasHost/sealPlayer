#pragma once

#include <QObject>
#include <QJsonObject>
#include <QQuickFramebufferObject>
#include <QString>
#include <QVariant>

#include <QtQml/qqmlregistration.h>

#include "playback_contract.h"

struct mpv_handle;
struct mpv_render_context;

namespace seal {

class ShellReporter;

/// libmpv wrapper exposed to QML as a QQuickFramebufferObject item.
///
/// Rendering: we create the mpv core (`mpv_create` / `mpv_initialize`) and,
/// once the QtQuick scene-graph GL context is available, a
/// `mpv_render_context` bound to that context. mpv renders into the FBO backing
/// this item (see MpvRenderer in the .cpp).
///
/// Control surface (properties / invokables) is consumed by qml/ControlBar.qml
/// and qml/TrackMenu.qml. Playback events for the shell are forwarded from the
/// mpv event queue to the single ShellReporter on the Qt thread; this class
/// never writes stdout itself (docs/protocol.md §3).
class MpvPlayer : public QQuickFramebufferObject {
    Q_OBJECT
    QML_ELEMENT
    /// True: video is drawn by vo=gpu-next into a native child window handed
    /// over with setVideoWindow(); this item then renders nothing. False:
    /// the legacy OpenGL render API draws into this item (compatibility).
    Q_PROPERTY(bool nativeVideo READ nativeVideo CONSTANT)
    Q_PROPERTY(double duration READ duration NOTIFY durationChanged)
    Q_PROPERTY(double position READ position NOTIFY positionChanged)
    Q_PROPERTY(bool paused READ paused NOTIFY pausedChanged)
    Q_PROPERTY(double speed READ speed NOTIFY speedChanged)
    Q_PROPERTY(int volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool muted READ muted WRITE setMuted NOTIFY mutedChanged)
    // True from loadFile() until the first frame is decoded (initial spinner).
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    // True while mpv has stalled waiting for the network cache to refill.
    Q_PROPERTY(bool buffering READ buffering NOTIFY bufferingChanged)
    // Absolute timestamp (seconds) up to which the demuxer has buffered.
    Q_PROPERTY(double bufferPos READ bufferPos NOTIFY bufferPosChanged)
    // Current network read rate in bytes per second (0 when idle / unknown).
    Q_PROPERTY(double bufferSpeed READ bufferSpeed NOTIFY bufferSpeedChanged)
    // Video scaling mode: 0 fit (letterbox), 1 stretch, 2 crop (pan-scan).
    Q_PROPERTY(int videoAspect READ videoAspect WRITE setVideoAspect NOTIFY videoAspectChanged)

public:
    explicit MpvPlayer(QQuickItem* parent = nullptr);
    ~MpvPlayer() override;

    /// mpv parses config files while it initializes, so the path of the
    /// user-supplied mpv.conf has to be known before the player object
    /// exists (reference: 自定义 mpv.conf).
    static void setPendingConfigFile(const QString& path);

    /// The QML-created MpvPlayer must own the same single stdout writer as
    /// PlaybackSession, including for property-change events that mpv queues
    /// during construction (before attachPlayer() runs). main() installs it
    /// before the QML engine loads Main.qml. Non-owning; outlives this item.
    static void setPendingShellReporter(ShellReporter* reporter);

    /// Video output mode for players created from now on
    /// (usesNativeVideoOutput()); main() sets it from the startup payload.
    static void setPendingNativeVideo(bool native);

    bool nativeVideo() const { return m_nativeVideo; }

    /// Native mode: the QWindow whose HWND mpv draws into (`wid`). Must be
    /// called before the first loadFile().
    Q_INVOKABLE void setVideoWindow(QObject* window);

    /// Native mode: keep QWindowKit's frame rules for the player window off a
    /// Qt child window inside it (the video window and the chrome overlay),
    /// or its client area drifts 2 px down after maximize, resize or full
    /// screen. See child_window_guard.h.
    Q_INVOKABLE void guardChildWindow(QObject* window);

    /// Native mode: detach mpv from the video window (vo=null) while that
    /// window still exists. Must run before the window is destroyed: mpv's
    /// render thread owns a child of it, and tearing the parent down first
    /// deadlocks the GUI thread against that thread. Idempotent; also run by
    /// destroyMpv() as a fallback.
    Q_INVOKABLE void releaseVideoOutput();

    // QQuickFramebufferObject
    Renderer* createRenderer() const override;
    /// Synchronised teardown point: frees the mpv render context and detaches
    /// callbacks before the core is destroyed (libmpv requires that order).
    void releaseResources() override;

    // --- configuration (called from main before first frame) ---------------

    /// Apply the structured playbackOptions contract. Protected render,
    /// authentication, script and event options are ignored defensively.
    /// [mediaSource] is the Emby MediaSource JSON of the item being played;
    /// the rendering policy (HDR / Dolby Vision) derives from it.
    void applyPlaybackOptions(const QJsonObject& options,
                              const QJsonObject& mediaSource = QJsonObject());

    /// Re-apply only the rendering policy (HDR / Dolby Vision). Used when the
    /// player switches to another item whose video has a different dynamic
    /// range.
    void applyRenderOptions(const QJsonObject& options,
                            const QJsonObject& mediaSource);

    /// Set an HTTP header field string for network streams, e.g.
    /// "X-Emby-Token: <token>". Applied via the `http-header-fields` option.
    void setHttpHeaderFields(const QString& headerFields);

    // --- playback control ---------------------------------------------------

    /// [audioFile] non-empty: also open it as an external audio source (the
    /// same URL for a split-connection mp4, docs/troubleshooting.md). It is
    /// reset on every call, like `start`.
    Q_INVOKABLE void loadFile(const QString& url, double startSeconds = 0.0,
                              const QString& audioFile = QString());
    Q_INVOKABLE void togglePause();
    Q_INVOKABLE void setPaused(bool paused);
    Q_INVOKABLE void seekAbsolute(double seconds);
    Q_INVOKABLE void seekRelative(double deltaSeconds);
    Q_INVOKABLE void setSpeed(double speed);

    /// Select audio / subtitle track by mpv id. For Emby streams the mpv track
    /// id usually equals (stream index + 1); the TrackController maps Emby
    /// stream indices to mpv ids. -1 / "no" disables.
    Q_INVOKABLE void setAudioTrack(int mpvId);
    Q_INVOKABLE void setSubtitleTrack(int mpvId);
    Q_INVOKABLE void setSecondarySubtitleTrack(int mpvId);

    /// Add an external subtitle file/URL and select it.
    Q_INVOKABLE void addSubtitle(const QString& url, const QString& title,
                                 const QString& lang);
    Q_INVOKABLE void addSecondarySubtitle(const QString& url,
                                          const QString& title,
                                          const QString& lang,
                                          int expectedMpvId);

    // --- subtitle appearance ------------------------------------------------

    Q_INVOKABLE void setSubtitleFontSize(int size);
    Q_INVOKABLE void setSubtitleDelay(double seconds);

    /// Set an arbitrary mpv property (used by the subtitle style controller;
    /// not exposed to QML so the option whitelist stays authoritative).
    void setMpvProperty(const QString& name, const QVariant& value) {
        setProperty(name, value);
    }

    /// Runtime hardware/software decoder switch. `hwdec` is a writable mpv
    /// property: with the bundled libmpv, setting it while a file plays
    /// changes `hwdec-current` immediately (d3d11va-copy <-> no) without a
    /// reload, so the control-bar toggle takes effect on the spot.
    void setHwdec(const QString& value) {
        setProperty(QStringLiteral("hwdec"), QVariant(value));
    }

    // --- property getters ---------------------------------------------------

    double duration() const { return m_duration; }
    double position() const { return m_position; }
    bool paused() const { return m_paused; }
    double speed() const { return m_speed; }
    int volume() const { return m_volume; }
    bool muted() const { return m_muted; }
    bool loading() const { return m_loading; }
    bool buffering() const { return m_buffering; }
    double bufferPos() const { return m_bufferPos; }
    double bufferSpeed() const { return m_bufferSpeed; }

    /// Jump to the previous / next chapter of the container (mpv `chapter`).
    Q_INVOKABLE void seekChapter(int delta);

    int videoAspect() const { return m_videoAspect; }
    /// 0 fit: keepaspect=yes panscan=0 · 1 stretch: keepaspect=no ·
    /// 2 crop: keepaspect=yes panscan=1 (reference player mapping).
    void setVideoAspect(int mode);

    /// Toggle mpv's built-in statistics overlay (stats script binding).
    Q_INVOKABLE void toggleStats();

    /// Save the current frame (with subtitles) as PNG under
    /// Pictures/sealPlayer/Screenshots. Emits screenshotSaved / screenshotFailed.
    Q_INVOKABLE void takeScreenshot(const QString& titleHint);

    void setVolume(int volume);
    void setMuted(bool muted);

    // Internals used by the renderer.
    mpv_handle* handle() const { return m_mpv; }
    void setRenderContext(mpv_render_context* ctx) { m_renderCtx = ctx; }
    mpv_render_context* renderContext() const { return m_renderCtx; }

signals:
    void durationChanged();
    void positionChanged();
    void pausedChanged();
    void speedChanged();
    void volumeChanged();
    void mutedChanged();
    void loadingChanged();
    void bufferingChanged();
    void bufferPosChanged();
    void bufferSpeedChanged();
    void videoAspectChanged();
    void screenshotSaved(const QString& path);
    void screenshotFailed();
    void fileLoaded();
    /// mpv finished the current file. [reason] is mpv_end_file_reason (0 eof,
    /// 2 stop, 3 quit, 4 error, 5 redirect); [error] is the mpv_error code for
    /// reason 4.
    void endReached(int reason, int error);
    /// Playback ran into the end of the file while keep-open holds the last
    /// frame (mpv `eof-reached` turned true).
    void eofReached();

private slots:
    /// Drains the mpv event queue on the Qt thread.
    void onMpvEvents();

private:
    static void onMpvWakeup(void* ctx);
    void handleMpvEvent(void* event); // void* = mpv_event*
    void releaseVideoOutputImpl(bool forwardEvents);
    /// Idempotent, ordered mpv teardown (detach callbacks -> free render
    /// context -> destroy core). Safe to call from releaseResources() and the
    /// destructor; the render thread is synchronised at those points.
    void destroyMpv();
    void command(const QVariant& args);
    void setOption(const QString& name, const QVariant& value);
    void setProperty(const QString& name, const QVariant& value);
    void observeProperties();

    /// Property reads used only to fill the raw event payloads. Returns the
    /// `has*` flags that distinguish a missing property from a valid -1, so
    /// the two playlist_pos priority rules stay pure and unit-testable.
    PlaylistPositions readPlaylistPositions() const;
    double timePosOrZero() const;
    QString stringPropertyOrEmpty(const char* name) const;

    mpv_handle* m_mpv = nullptr;
    ShellReporter* m_reporter = nullptr;
    mpv_render_context* m_renderCtx = nullptr;

    double m_duration = 0.0;
    double m_position = 0.0;
    bool m_paused = false;
    double m_speed = 1.0;
    int m_volume = 100;
    bool m_muted = false;
    bool m_loading = false;
    bool m_buffering = false;
    bool m_nativeVideo = false;
    bool m_videoReleased = false;
    double m_bufferPos = 0.0;
    double m_bufferSpeed = 0.0;
    int m_videoAspect = 0;
};

} // namespace seal
