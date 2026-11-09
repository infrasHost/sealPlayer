#include "mpv_player.h"

#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTextStream>

#include "child_window_guard.h"
#include "playback_contract.h"
#include "render_contract.h"
#include "shell_reporter.h"

#include <QMetaObject>
#include <QOpenGLContext>
#include <QOpenGLFramebufferObject>
#include <QPointer>
#include <QQuickItem>
#include <QQuickOpenGLUtils>
#include <QQuickWindow>
#include <QWindow>
#include <QElapsedTimer>

#ifdef Q_OS_WIN
#include <windows.h>
#endif
#include <QJsonValue>

#include <mpv/client.h>
#include <mpv/render_gl.h>

#include <clocale>
#include <stdexcept>

namespace seal {

namespace {

// mpv requires the C numeric locale; Qt may have changed it.
void ensureCLocale() { std::setlocale(LC_NUMERIC, "C"); }

// Resolve a GL function for mpv's render API via the current QOpenGLContext.
void* getProcAddress(void* ctx, const char* name) {
    Q_UNUSED(ctx);
    QOpenGLContext* glctx = QOpenGLContext::currentContext();
    if (glctx == nullptr) return nullptr;
    return reinterpret_cast<void*>(glctx->getProcAddress(name));
}

} // namespace

// ---------------------------------------------------------------------------
// Renderer — runs on the scene-graph render thread.
// ---------------------------------------------------------------------------

class MpvRenderer : public QQuickFramebufferObject::Renderer {
public:
    // A weak reference: the GUI-thread MpvPlayer can be torn down before the
    // render thread finishes deleting this renderer, so a raw pointer would
    // dangle. Every use below is guarded by isNull().
    explicit MpvRenderer(const QPointer<MpvPlayer>& player) : m_player(player) {}

    // The mpv render context is owned and freed by MpvPlayer::destroyMpv()
    // (before the core is destroyed), not here. This destructor therefore
    // owns no GL resources and is intentionally empty.
    ~MpvRenderer() override = default;

    QOpenGLFramebufferObject* createFramebufferObject(const QSize& size) override {
        ensureRenderContext();
        return new QOpenGLFramebufferObject(size);
    }

    void render() override {
        if (m_player.isNull()) return;
        mpv_render_context* ctx = m_player->renderContext();
        if (ctx == nullptr) return;

        QOpenGLFramebufferObject* fbo = framebufferObject();
        mpv_opengl_fbo mpvFbo{
            static_cast<int>(fbo->handle()),
            fbo->width(),
            fbo->height(),
            0,
        };
        // QQuickFramebufferObject already accounts for the GL (bottom-left) vs
        // Qt Quick (top-left) origin when it composites the FBO into the scene.
        // Asking mpv to FLIP_Y as well would flip twice and render upside-down,
        // so leave mpv's output in native GL orientation (FLIP_Y=0).
        int flipY = 0;
        mpv_render_param params[]{
            {MPV_RENDER_PARAM_OPENGL_FBO, &mpvFbo},
            {MPV_RENDER_PARAM_FLIP_Y, &flipY},
            {MPV_RENDER_PARAM_INVALID, nullptr},
        };
        mpv_render_context_render(ctx, params);

        // Restore the state Qt expects after mpv drew (Qt6 free function).
        QQuickOpenGLUtils::resetOpenGLState();
    }

private:
    void ensureRenderContext() {
        if (m_player.isNull() || m_player->handle() == nullptr) return;
        if (m_player->renderContext() != nullptr) return;
        // vo=gpu-next draws into its own window; a render context would fail.
        if (m_player->nativeVideo()) return;

        mpv_opengl_init_params glInit{getProcAddress, nullptr};
        // QQuickFramebufferObject drives rendering through its own update and
        // render lifecycle. Do not enable libmpv's ADVANCED_CONTROL contract:
        // that mode additionally requires every wakeup to be acknowledged via
        // mpv_render_context_update(), otherwise the core can block while the
        // first video frame is being initialized.
        int advanced = 0;
        mpv_render_param params[]{
            {MPV_RENDER_PARAM_API_TYPE,
             const_cast<char*>(MPV_RENDER_API_TYPE_OPENGL)},
            {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &glInit},
            {MPV_RENDER_PARAM_ADVANCED_CONTROL, &advanced},
            {MPV_RENDER_PARAM_INVALID, nullptr},
        };

        mpv_render_context* ctx = nullptr;
        if (mpv_render_context_create(&ctx, m_player->handle(), params) < 0) {
            return; // leave null; render() becomes a no-op
        }
        m_player->setRenderContext(ctx);

        // Ask for a QtQuick update whenever mpv has a new frame. The callback
        // captures a raw MpvPlayer*, but MpvPlayer::destroyMpv() always
        // detaches it (and frees the render context) before the core is
        // destroyed, so the pointer can never be used after the item dies.
        mpv_render_context_set_update_callback(
            ctx,
            [](void* p) {
                auto* self = static_cast<MpvPlayer*>(p);
                QMetaObject::invokeMethod(self, "update", Qt::QueuedConnection);
            },
            static_cast<MpvPlayer*>(m_player.data()));
    }

    QPointer<MpvPlayer> m_player;
};

// ---------------------------------------------------------------------------
// MpvPlayer
// ---------------------------------------------------------------------------

namespace {

// Config file mpv should parse; mpv only reads config files while it
// initializes, so it is handed over before the player object is created.
QString g_pendingConfigFile;

// The single stdout writer, installed by main() before the QML engine creates
// this item. mpv queues property-change events during construction, so the
// reporter must already be present when observeProperties() runs — attaching
// it later from PlaybackSession::attachPlayer() would drop the initial
// pause/speed notifications that the retired Lua reporter used to emit.
ShellReporter* g_pendingShellReporter = nullptr;

bool g_pendingNativeVideo = false;

} // namespace

void MpvPlayer::setPendingNativeVideo(bool native) {
    g_pendingNativeVideo = native;
}

void MpvPlayer::releaseVideoOutput() { releaseVideoOutputImpl(true); }

void MpvPlayer::releaseVideoOutputImpl(bool forwardEvents) {
    if (!m_nativeVideo || m_videoReleased || m_mpv == nullptr) return;
    // Set first: a re-entrant call (an event handled below closing the
    // window again) must not start a second wait.
    m_videoReleased = true;
    // Asynchronous on purpose: destroying mpv's child window sends messages
    // to its parent, which this (GUI) thread owns. A synchronous call would
    // block this thread while mpv waits for it. Wait for the reply while
    // still letting Windows deliver those sent messages (PeekMessage does).
    constexpr uint64_t kReplyId = 0x5ea1c105e;
    const char* none = "null";
    const int err = mpv_set_property_async(m_mpv, kReplyId, "vo",
                                           MPV_FORMAT_STRING, &none);
    if (err < 0) {
        QTextStream(stderr) << "sealPlayer-player: could not release the "
                               "video output: "
                            << mpv_error_string(err) << '\n';
        return;
    }
    QElapsedTimer timer;
    timer.start();
    while (timer.elapsed() < 3000) {
#ifdef Q_OS_WIN
        MSG msg;
        PeekMessageW(&msg, nullptr, 0, 0, PM_NOREMOVE);
#endif
        mpv_event* event = mpv_wait_event(m_mpv, 0.02);
        if (event->event_id == MPV_EVENT_NONE) continue;
        if (event->event_id == MPV_EVENT_SET_PROPERTY_REPLY &&
            event->reply_userdata == kReplyId) {
            if (event->error < 0) {
                QTextStream(stderr)
                    << "sealPlayer-player: releasing the video output "
                       "failed: "
                    << mpv_error_string(event->error) << '\n';
            }
            return;
        }
        // Keep the shell informed (final time-pos / pause / end-file) while
        // waiting; skipped from destroyMpv(), where the object is going away.
        if (forwardEvents) handleMpvEvent(event);
        if (m_mpv == nullptr) return;
    }
    QTextStream(stderr) << "sealPlayer-player: video output not released "
                           "after 3 s; closing anyway" << '\n';
}

void MpvPlayer::setVideoWindow(QObject* window) {
    if (!m_nativeVideo || m_mpv == nullptr) return;
    auto* qwindow = qobject_cast<QWindow*>(window);
    if (qwindow == nullptr) {
        QTextStream(stderr) << "sealPlayer-player: no native video window; "
                               "mpv will open its own" << '\n';
        return;
    }
    // winId() creates the native handle if needed. The handle survives Qt
    // re-parenting it into the WindowContainer and QWindowKit recreating the
    // top-level HWND, so mpv keeps drawing into the same child window.
    int64_t wid = static_cast<int64_t>(qwindow->winId());
    const int err = mpv_set_option(m_mpv, "wid", MPV_FORMAT_INT64, &wid);
    if (err < 0) {
        QTextStream(stderr) << "sealPlayer-player: mpv rejected the video "
                               "window: "
                            << mpv_error_string(err) << '\n';
    }
}

void MpvPlayer::guardChildWindow(QObject* window) {
    guardChildWindowFrame(qobject_cast<QWindow*>(window));
}

void MpvPlayer::setPendingConfigFile(const QString& path) {
    g_pendingConfigFile = path;
}

void MpvPlayer::setPendingShellReporter(ShellReporter* reporter) {
    g_pendingShellReporter = reporter;
}

MpvPlayer::MpvPlayer(QQuickItem* parent) : QQuickFramebufferObject(parent) {
    m_reporter = g_pendingShellReporter;
    m_nativeVideo = g_pendingNativeVideo;
    // QQuickWindow::setPersistentGraphics/SceneGraph are GUI-thread-only and
    // must be set before the window first renders. createRenderer() runs on
    // the scene-graph render thread and must never touch the window, so set
    // them here (GUI thread) as soon as a window is assigned. window() is
    // null at construction time, hence the connection rather than a direct
    // call; the context object (this) makes it auto-disconnect on destruction.
    connect(this, &QQuickItem::windowChanged, this,
            [](QQuickWindow* window) {
                if (window == nullptr) return;
                window->setPersistentGraphics(true);
                window->setPersistentSceneGraph(true);
            });
    ensureCLocale();
    m_mpv = mpv_create();
    if (m_mpv == nullptr) {
        throw std::runtime_error("Failed to create mpv instance");
    }

    // The video output is fixed for the process and established before mpv
    // is initialized. It is intentionally not exposed to custom options.
    for (const MpvOption& option : videoOutputMpvOptions(m_nativeVideo)) {
        mpv_set_option_string(m_mpv, option.name.toUtf8().constData(),
                              option.value.toString().toUtf8().constData());
    }

    // Opt-in native diagnostics for package smoke tests and support logs.
    // Keep normal launches quiet: ShellReporter owns the stdout protocol,
    // while mpv diagnostics go to stderr only when SEALPLAYER_MPV_LOG is set.
    const QByteArray requestedLogLevel = qgetenv("SEALPLAYER_MPV_LOG");
    if (!requestedLogLevel.isEmpty()) {
        mpv_request_log_messages(m_mpv, requestedLogLevel.constData());
    }

    // The user's own mpv.conf (reference: 自定义 mpv.conf) is parsed by mpv
    // itself, so it is included before the core is initialized. Options the
    // shell sets through the API keep their priority and win over the file.
    if (!g_pendingConfigFile.isEmpty()) {
        const int err = mpv_set_option_string(
            m_mpv, "include", g_pendingConfigFile.toUtf8().constData());
        if (err < 0) {
            QTextStream(stderr)
                << "sealPlayer-player: mpv refused the user mpv.conf: "
                << mpv_error_string(err) << '\n';
        }
    }

    // Network resilience (reference: FUN_1401a86b0.c:87-98) is established
    // before mpv_initialize() and deliberately comes AFTER the user's
    // mpv.conf, so the structured values win over the file. The same options
    // are re-applied by applyPlaybackOptions() before each loadfile.
    // reconnect* belongs to FFmpeg's stream/protocol layer: with the
    // reference's demuxer-lavf-o mpv logged "Could not set AVOption
    // reconnect='1'" and silently ignored them.
    mpv_set_option_string(m_mpv, "network-timeout", "30");
    mpv_set_option_string(
        m_mpv, "stream-lavf-o",
        "reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,"
        "reconnect_delay_max=31");

    // Route mpv wakeups to the Qt thread via a queued slot.
    mpv_set_wakeup_callback(m_mpv, &MpvPlayer::onMpvWakeup, this);

    if (mpv_initialize(m_mpv) < 0) {
        throw std::runtime_error("mpv failed to initialize");
    }
    observeProperties();
    // QQuickFramebufferObject already accounts for the OpenGL (bottom-left
    // origin) vs Qt Quick (top-left origin) flip when it composites the FBO, so
    // mpv must NOT flip as well (FLIP_Y=0) — a second flip renders upside-down.
}

MpvPlayer::~MpvPlayer() {
    // releaseResources() normally performed the ordered teardown before the
    // item was destroyed. Call it here too as a fallback for an item that
    // never entered a scene graph; destroyMpv() is idempotent.
    destroyMpv();
}

void MpvPlayer::releaseResources() {
    // Qt calls this at a point synchronised with the render thread when the
    // item leaves the scene graph, before it is destroyed. It is the single
    // ordered teardown point: the render context is freed and the callbacks
    // detached BEFORE mpv_destroy() — the order libmpv requires.
    destroyMpv();
    QQuickFramebufferObject::releaseResources();
}

void MpvPlayer::destroyMpv() {
    if (m_mpv == nullptr && m_renderCtx == nullptr) return; // already done

    // 1. Stop wakeups that would post events to this object on the Qt thread.
    if (m_mpv != nullptr) {
        mpv_set_wakeup_callback(m_mpv, nullptr, nullptr);
    }
    // 1b. Native mode: drop the video output first (see releaseVideoOutput).
    releaseVideoOutputImpl(false);
    // 2. Detach the render update callback (it captures a raw MpvPlayer*)
    //    and free the render context. libmpv requires every render context
    //    to be freed before the core is destroyed. At teardown mpv tolerates
    //    freeing the GL context without it being current; any residual GL
    //    objects are released together with the QQuickWindow's context.
    if (m_renderCtx != nullptr) {
        mpv_render_context_set_update_callback(m_renderCtx, nullptr, nullptr);
        mpv_render_context_free(m_renderCtx);
        m_renderCtx = nullptr;
    }
    // 3. Destroy the core last.
    if (m_mpv != nullptr) {
        mpv_destroy(m_mpv);
        m_mpv = nullptr;
    }
}

QQuickFramebufferObject::Renderer* MpvPlayer::createRenderer() const {
    // Runs on the scene-graph render thread: only construct the renderer and
    // hand it a weak reference. GUI-only window state is configured in the
    // constructor, never here.
    return new MpvRenderer(QPointer<MpvPlayer>(const_cast<MpvPlayer*>(this)));
}

// --- configuration ---------------------------------------------------------

void MpvPlayer::applyPlaybackOptions(const QJsonObject& options,
                                     const QJsonObject& mediaSource) {
    for (const MpvOption& option :
         buildPlaybackMpvOptions(options, mediaSource)) {
        if (option.name == QLatin1String("log-file")) {
            // mpv does not create missing directories for the log.
            QDir().mkpath(QFileInfo(option.value.toString()).path());
        }
        setOption(option.name, option.value);
    }
}

void MpvPlayer::applyRenderOptions(const QJsonObject& options,
                                   const QJsonObject& mediaSource) {
    for (const MpvOption& option :
         buildRenderMpvOptions(renderPreferencesFor(options),
                               detectDisplayKind(mediaSource), mediaSource)) {
        setOption(option.name, option.value);
    }
}

void MpvPlayer::setHttpHeaderFields(const QString& headerFields) {
    if (headerFields.isEmpty()) {
        // An empty list: no custom header is sent at all. (Setting an empty
        // string would leave one empty entry in the list.)
        setOption(QStringLiteral("http-header-fields"), QVariantList());
        return;
    }
    setOption(QStringLiteral("http-header-fields"), headerFields);
}

// --- playback control -------------------------------------------------------

void MpvPlayer::loadFile(const QString& url, double startSeconds,
                         const QString& audioFile) {
    // `start` is sticky across loadfile calls: reset it explicitly so an
    // episode switch does not inherit the previous resume position.
    setOption(QStringLiteral("start"),
              startSeconds > 0.0
                  ? QStringLiteral("+%1").arg(startSeconds, 0, 'f', 3)
                  : QStringLiteral("none"));
    // A node array, not a path-list string: a URL may contain the list
    // separator. Sticky like `start`, so it is always reset.
    setOption(QStringLiteral("audio-files"),
              audioFile.isEmpty() ? QVariantList{} : QVariantList{audioFile});
    if (!m_loading) {
        m_loading = true;
        emit loadingChanged();
    }
    command(QVariantList{QStringLiteral("loadfile"), url});
}

void MpvPlayer::togglePause() { setPaused(!m_paused); }

void MpvPlayer::setPaused(bool paused) {
    setProperty(QStringLiteral("pause"), paused);
}

void MpvPlayer::seekAbsolute(double seconds) {
    command(QVariantList{QStringLiteral("seek"), seconds,
                         QStringLiteral("absolute")});
}

void MpvPlayer::seekRelative(double deltaSeconds) {
    command(QVariantList{QStringLiteral("seek"), deltaSeconds,
                         QStringLiteral("relative")});
}

void MpvPlayer::seekChapter(int delta) {
    command(QVariantList{QStringLiteral("add"), QStringLiteral("chapter"),
                         delta});
}

void MpvPlayer::setVideoAspect(int mode) {
    if (mode < 0 || mode > 2) return;
    switch (mode) {
    case 1:
        setProperty(QStringLiteral("keepaspect"), QStringLiteral("no"));
        setProperty(QStringLiteral("panscan"), 0.0);
        break;
    case 2:
        setProperty(QStringLiteral("keepaspect"), QStringLiteral("yes"));
        setProperty(QStringLiteral("panscan"), 1.0);
        break;
    default:
        setProperty(QStringLiteral("keepaspect"), QStringLiteral("yes"));
        setProperty(QStringLiteral("panscan"), 0.0);
        break;
    }
    if (m_videoAspect != mode) {
        m_videoAspect = mode;
        emit videoAspectChanged();
    }
}

void MpvPlayer::toggleStats() {
    command(QVariantList{QStringLiteral("script-binding"),
                         QStringLiteral("stats/display-stats-toggle")});
}

void MpvPlayer::takeScreenshot(const QString& titleHint) {
    // Same location policy as the reference player: Pictures, else Movies,
    // else the working directory.
    QString base =
        QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    if (base.isEmpty()) {
        base = QStandardPaths::writableLocation(QStandardPaths::MoviesLocation);
    }
    if (base.isEmpty()) base = QDir::currentPath();
    const QString dir =
        QDir(base).filePath(QStringLiteral("sealPlayer/Screenshots"));
    if (!QDir().mkpath(dir)) {
        emit screenshotFailed();
        return;
    }
    QString title = titleHint;
    title.replace(QRegularExpression(QStringLiteral("[\\\\/:*?\"<>|]+")),
                  QStringLiteral("_"));
    title = title.simplified();
    if (title.isEmpty()) title = QStringLiteral("screenshot");
    const QString file = QDir(dir).filePath(
        QStringLiteral("%1_%2.png")
            .arg(title, QDateTime::currentDateTime().toString(
                            QStringLiteral("yyyyMMdd_HHmmss_zzz"))));
    // Asynchronous in mpv; report the target path (mpv logs failures itself).
    command(QVariantList{QStringLiteral("screenshot-to-file"), file,
                         QStringLiteral("subtitles")});
    emit screenshotSaved(file);
}

void MpvPlayer::setSpeed(double speed) {
    setProperty(QStringLiteral("speed"), speed);
}

void MpvPlayer::setAudioTrack(int mpvId) {
    setProperty(QStringLiteral("aid"),
                mpvId < 0 ? QVariant(QStringLiteral("no")) : QVariant(mpvId));
}

void MpvPlayer::setSubtitleTrack(int mpvId) {
    setProperty(QStringLiteral("sid"),
                mpvId < 0 ? QVariant(QStringLiteral("no")) : QVariant(mpvId));
}

void MpvPlayer::setSecondarySubtitleTrack(int mpvId) {
    setProperty(QStringLiteral("secondary-sid"),
                mpvId < 0 ? QVariant(QStringLiteral("no")) : QVariant(mpvId));
}

void MpvPlayer::addSubtitle(const QString& url, const QString& title,
                            const QString& lang) {
    // `sub-add <url> select <title> <lang>` adds and selects the track.
    command(QVariantList{QStringLiteral("sub-add"), url,
                         QStringLiteral("select"), title, lang});
}

void MpvPlayer::addSecondarySubtitle(const QString& url,
                                     const QString& title,
                                     const QString& lang,
                                     int expectedMpvId) {
    command(QVariantList{QStringLiteral("sub-add"), url,
                         QStringLiteral("auto"), title, lang});
    setSecondarySubtitleTrack(expectedMpvId);
}

void MpvPlayer::setSubtitleFontSize(int size) {
    setProperty(QStringLiteral("sub-font-size"), size);
}

void MpvPlayer::setSubtitleDelay(double seconds) {
    setProperty(QStringLiteral("sub-delay"), seconds);
}

void MpvPlayer::setVolume(int volume) {
    setProperty(QStringLiteral("volume"), volume);
}

void MpvPlayer::setMuted(bool muted) {
    setProperty(QStringLiteral("mute"), muted);
}

// --- event handling ---------------------------------------------------------

void MpvPlayer::onMpvWakeup(void* ctx) {
    auto* self = static_cast<MpvPlayer*>(ctx);
    QMetaObject::invokeMethod(self, "onMpvEvents", Qt::QueuedConnection);
}

void MpvPlayer::onMpvEvents() {
    if (m_mpv == nullptr) return;
    while (true) {
        mpv_event* event = mpv_wait_event(m_mpv, 0);
        if (event->event_id == MPV_EVENT_NONE) break;
        handleMpvEvent(event);
    }
}

// --- raw event payload helpers (docs/protocol.md §3.2) ----------------------

PlaylistPositions MpvPlayer::readPlaylistPositions() const {
    PlaylistPositions out;
    if (m_mpv == nullptr) return out;
    qint64 value = -1;
    if (mpv_get_property(m_mpv, "playlist-pos", MPV_FORMAT_INT64, &value) >= 0) {
        out.hasPlaylistPos = true;
        out.playlistPos = value;
    }
    value = -1;
    if (mpv_get_property(m_mpv, "playlist-playing-pos", MPV_FORMAT_INT64,
                         &value) >= 0) {
        out.hasPlayingPos = true;
        out.playingPos = value;
    }
    return out;
}

double MpvPlayer::timePosOrZero() const {
    if (m_mpv == nullptr) return 0.0;
    double value = 0.0;
    return mpv_get_property(m_mpv, "time-pos", MPV_FORMAT_DOUBLE, &value) >= 0
               ? value
               : 0.0;
}

QString MpvPlayer::stringPropertyOrEmpty(const char* name) const {
    if (m_mpv == nullptr) return {};
    char* value = nullptr;
    if (mpv_get_property(m_mpv, name, MPV_FORMAT_STRING, &value) < 0 ||
        value == nullptr) {
        return {};
    }
    const QString result = QString::fromUtf8(value);
    mpv_free(value);
    return result;
}

void MpvPlayer::handleMpvEvent(void* ev) {
    auto* event = static_cast<mpv_event*>(ev);
    switch (event->event_id) {
    case MPV_EVENT_LOG_MESSAGE: {
        auto* message = static_cast<mpv_event_log_message*>(event->data);
        if (message != nullptr) {
            fprintf(stderr, "mpv[%s] %s: %s", message->level,
                    message->prefix, message->text);
            fflush(stderr);
        }
        break;
    }
    // start-file and seek are enabled by default (mpv/client.h:
    // mpv_request_event — "all events are enabled by default, except TICK").
    case MPV_EVENT_START_FILE: {
        auto* start = static_cast<mpv_event_start_file*>(event->data);
        StartFileEvent data;
        data.hasEntryId = start != nullptr && start->playlist_entry_id >= 0;
        if (start != nullptr) data.entryId = start->playlist_entry_id;
        data.playlistPos = playlistPosForBoundary(readPlaylistPositions());
        if (m_reporter != nullptr) m_reporter->reportStartFile(data);
        break;
    }
    case MPV_EVENT_SEEK: {
        SeekEvent data;
        data.playlistPos = playlistPosForEvent(readPlaylistPositions());
        data.timePos = timePosOrZero();
        if (m_reporter != nullptr) m_reporter->reportSeek(data);
        break;
    }
    case MPV_EVENT_FILE_LOADED:
        if (m_loading) {
            m_loading = false;
            emit loadingChanged();
        }
        emit fileLoaded();
        {
            FileLoadedEvent data;
            data.playlistPos = playlistPosForEvent(readPlaylistPositions());
            data.timePos = timePosOrZero();
            data.mediaTitle = stringPropertyOrEmpty("media-title");
            data.path = stringPropertyOrEmpty("path");
            if (m_reporter != nullptr) m_reporter->reportFileLoaded(data);
        }
        break;
    case MPV_EVENT_END_FILE: {
        // A file that failed to open never emits FILE_LOADED. Without this
        // reset the QML BusyOverlay stays up forever ("正在加载…"), even when
        // the session is already retrying or about to give up. A reload from
        // PlaybackSession::onEndFile() calls loadFile() again, which re-arms
        // the loading state; this only clears a genuinely finished attempt.
        if (m_loading) {
            m_loading = false;
            emit loadingChanged();
        }
        auto* end = static_cast<mpv_event_end_file*>(event->data);
        if (m_reporter != nullptr) {
            EndFileEvent data;
            data.hasEntryId = end != nullptr && end->playlist_entry_id >= 0;
            if (end != nullptr) {
                data.entryId = end->playlist_entry_id;
                data.reasonCode = static_cast<int>(end->reason);
                if (end->error != 0) {
                    data.errorString =
                        QString::fromUtf8(mpv_error_string(end->error));
                }
            }
            data.playlistPos = playlistPosForBoundary(readPlaylistPositions());
            data.timePos = timePosOrZero();
            m_reporter->reportEndFile(data);
        }
        emit endReached(end != nullptr ? static_cast<int>(end->reason) : -1,
                        end != nullptr ? end->error : 0);
        break;
    }
    case MPV_EVENT_PROPERTY_CHANGE: {
        auto* prop = static_cast<mpv_event_property*>(event->data);
        const QString name = QString::fromUtf8(prop->name);
        if (prop->format == MPV_FORMAT_DOUBLE && prop->data != nullptr) {
            const double value = *static_cast<double*>(prop->data);
            if (name == QLatin1String("time-pos")) {
                m_position = value;
                emit positionChanged();
                if (m_reporter != nullptr) {
                    TimePosEvent data;
                    data.playlistPos =
                        playlistPosForEvent(readPlaylistPositions());
                    data.timePos = value;
                    m_reporter->reportTimePos(data);
                }
            } else if (name == QLatin1String("duration")) {
                m_duration = value;
                emit durationChanged();
            } else if (name == QLatin1String("speed")) {
                m_speed = value;
                emit speedChanged();
                if (m_reporter != nullptr) {
                    SpeedEvent data;
                    data.playlistPos =
                        playlistPosForEvent(readPlaylistPositions());
                    data.speed = value;
                    m_reporter->reportSpeed(data);
                }
            } else if (name == QLatin1String("demuxer-cache-time")) {
                if (m_bufferPos != value) {
                    m_bufferPos = value;
                    emit bufferPosChanged();
                }
            }
        } else if (prop->format == MPV_FORMAT_FLAG && prop->data != nullptr) {
            const bool value = *static_cast<int*>(prop->data) != 0;
            if (name == QLatin1String("pause")) {
                m_paused = value;
                emit pausedChanged();
                if (m_reporter != nullptr) {
                    PauseEvent data;
                    data.playlistPos =
                        playlistPosForEvent(readPlaylistPositions());
                    data.paused = value;
                    m_reporter->reportPause(data);
                }
            } else if (name == QLatin1String("mute")) {
                m_muted = value;
                emit mutedChanged();
            } else if (name == QLatin1String("paused-for-cache")) {
                if (m_buffering != value) {
                    m_buffering = value;
                    emit bufferingChanged();
                }
            } else if (name == QLatin1String("eof-reached")) {
                if (value) emit eofReached();
            }
        } else if (prop->format == MPV_FORMAT_INT64 && prop->data != nullptr) {
            const int value = static_cast<int>(*static_cast<int64_t*>(prop->data));
            if (name == QLatin1String("volume")) {
                m_volume = value;
                emit volumeChanged();
            } else if (name == QLatin1String("cache-speed")) {
                const double speed =
                    static_cast<double>(*static_cast<int64_t*>(prop->data));
                if (m_bufferSpeed != speed) {
                    m_bufferSpeed = speed;
                    emit bufferSpeedChanged();
                }
            }
        } else if (prop->format == MPV_FORMAT_NONE) {
            // Property became unavailable (file unloaded / no cache).
            if (name == QLatin1String("demuxer-cache-time") &&
                m_bufferPos != 0.0) {
                m_bufferPos = 0.0;
                emit bufferPosChanged();
            } else if (name == QLatin1String("cache-speed") &&
                       m_bufferSpeed != 0.0) {
                m_bufferSpeed = 0.0;
                emit bufferSpeedChanged();
            }
        }
        break;
    }
    default:
        break;
    }
}

void MpvPlayer::observeProperties() {
    mpv_observe_property(m_mpv, 0, "time-pos", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "duration", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "speed", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "pause", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "mute", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "paused-for-cache", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "eof-reached", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "demuxer-cache-time", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "cache-speed", MPV_FORMAT_INT64);
    mpv_observe_property(m_mpv, 0, "volume", MPV_FORMAT_INT64);
}

// --- mpv command / property helpers -----------------------------------------

namespace {

// Convert a QVariant into an mpv_node (owns nothing beyond the call scope).
// Supports the subset we use: string, bool, int, double, and list-of-those.
struct NodeArena {
    std::vector<QByteArray> strings; // keep utf8 buffers alive
    std::vector<mpv_node_list> lists;
    std::vector<std::vector<mpv_node>> listNodes;
};

mpv_node toNode(const QVariant& v, NodeArena& arena);

mpv_node toNode(const QVariant& v, NodeArena& arena) {
    mpv_node node;
    switch (v.typeId()) {
    case QMetaType::Bool:
        node.format = MPV_FORMAT_FLAG;
        node.u.flag = v.toBool() ? 1 : 0;
        break;
    case QMetaType::Int:
    case QMetaType::LongLong:
        node.format = MPV_FORMAT_INT64;
        node.u.int64 = v.toLongLong();
        break;
    case QMetaType::Double:
        node.format = MPV_FORMAT_DOUBLE;
        node.u.double_ = v.toDouble();
        break;
    case QMetaType::QVariantList: {
        const QVariantList vl = v.toList();
        arena.listNodes.emplace_back();
        auto& nodes = arena.listNodes.back();
        nodes.reserve(vl.size());
        for (const QVariant& item : vl) nodes.push_back(toNode(item, arena));
        arena.lists.push_back(mpv_node_list{
            static_cast<int>(nodes.size()), nodes.data(), nullptr});
        node.format = MPV_FORMAT_NODE_ARRAY;
        node.u.list = &arena.lists.back();
        break;
    }
    default: {
        arena.strings.push_back(v.toString().toUtf8());
        node.format = MPV_FORMAT_STRING;
        node.u.string = arena.strings.back().data();
        break;
    }
    }
    return node;
}

} // namespace

void MpvPlayer::command(const QVariant& args) {
    if (m_mpv == nullptr) return;
    NodeArena arena;
    mpv_node node = toNode(args, arena);
    mpv_command_node(m_mpv, &node, nullptr);
}

void MpvPlayer::setOption(const QString& name, const QVariant& value) {
    if (m_mpv == nullptr) return;
    NodeArena arena;
    mpv_node node = toNode(value, arena);
    mpv_set_option(m_mpv, name.toUtf8().constData(), MPV_FORMAT_NODE, &node);
}

void MpvPlayer::setProperty(const QString& name, const QVariant& value) {
    if (m_mpv == nullptr) return;
    NodeArena arena;
    mpv_node node = toNode(value, arena);
    mpv_set_property(m_mpv, name.toUtf8().constData(), MPV_FORMAT_NODE, &node);
}

} // namespace seal
