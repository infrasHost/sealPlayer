#include "mpv_player.h"

#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTextStream>

#include "playback_contract.h"
#include "render_contract.h"

#include <QMetaObject>
#include <QOpenGLContext>
#include <QOpenGLFramebufferObject>
#include <QQuickOpenGLUtils>
#include <QQuickWindow>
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
    explicit MpvRenderer(MpvPlayer* player) : m_player(player) {}

    ~MpvRenderer() override {
        // The render context is owned here (created lazily) and must be freed
        // on the render thread while the GL context is current.
        if (m_owned && m_player->renderContext() != nullptr) {
            mpv_render_context_free(m_player->renderContext());
            m_player->setRenderContext(nullptr);
        }
    }

    QOpenGLFramebufferObject* createFramebufferObject(const QSize& size) override {
        ensureRenderContext();
        return new QOpenGLFramebufferObject(size);
    }

    void render() override {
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
        if (m_player->renderContext() != nullptr) return;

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
        m_owned = true;

        // Ask for a QtQuick update whenever mpv has a new frame.
        MpvPlayer* player = m_player;
        mpv_render_context_set_update_callback(
            ctx,
            [](void* p) {
                auto* self = static_cast<MpvPlayer*>(p);
                QMetaObject::invokeMethod(self, "update", Qt::QueuedConnection);
            },
            player);
    }

    MpvPlayer* m_player;
    bool m_owned = false;
};

// ---------------------------------------------------------------------------
// MpvPlayer
// ---------------------------------------------------------------------------

namespace {

// Config file mpv should parse; mpv only reads config files while it
// initializes, so it is handed over before the player object is created.
QString g_pendingConfigFile;

} // namespace

void MpvPlayer::setPendingConfigFile(const QString& path) {
    g_pendingConfigFile = path;
}

MpvPlayer::MpvPlayer(QQuickItem* parent) : QQuickFramebufferObject(parent) {
    ensureCLocale();
    m_mpv = mpv_create();
    if (m_mpv == nullptr) {
        throw std::runtime_error("Failed to create mpv instance");
    }

    // The render protocol is immutable and must be established before mpv is
    // initialized. It is intentionally not exposed to custom options.
    mpv_set_option_string(m_mpv, "vo", "libmpv");

    // Opt-in native diagnostics for package smoke tests and support logs.
    // Keep normal launches quiet: reporter.lua owns the stdout protocol, while
    // mpv diagnostics go to stderr only when SEALPLAYER_MPV_LOG is set.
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
    if (m_mpv != nullptr) {
        mpv_set_wakeup_callback(m_mpv, nullptr, nullptr);
        // Render context is freed by the renderer on the render thread.
        mpv_destroy(m_mpv);
        m_mpv = nullptr;
    }
}

QQuickFramebufferObject::Renderer* MpvPlayer::createRenderer() const {
    window()->setPersistentGraphics(true);
    window()->setPersistentSceneGraph(true);
    return new MpvRenderer(const_cast<MpvPlayer*>(this));
}

// --- configuration ---------------------------------------------------------

void MpvPlayer::applyDefaultOptions() {
    for (const MpvOption& option : buildPlaybackMpvOptions({})) {
        setOption(option.name, option.value);
    }
}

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
         buildRenderMpvOptions(RenderPreferences::fromOptions(options),
                               detectDisplayKind(mediaSource))) {
        setOption(option.name, option.value);
    }
}

void MpvPlayer::loadReporterScript(const QString& scriptPath) {
    // `load-script` injects the lua that emits HILLS_MPV_EVENT: lines.
    command(QVariantList{QStringLiteral("load-script"), scriptPath});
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

void MpvPlayer::loadFile(const QString& url, double startSeconds) {
    // `start` is sticky across loadfile calls: reset it explicitly so an
    // episode switch does not inherit the previous resume position.
    setOption(QStringLiteral("start"),
              startSeconds > 0.0
                  ? QStringLiteral("+%1").arg(startSeconds, 0, 'f', 3)
                  : QStringLiteral("none"));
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
    case MPV_EVENT_FILE_LOADED:
        if (m_loading) {
            m_loading = false;
            emit loadingChanged();
        }
        emit fileLoaded();
        break;
    case MPV_EVENT_END_FILE: {
        auto* end = static_cast<mpv_event_end_file*>(event->data);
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
            } else if (name == QLatin1String("duration")) {
                m_duration = value;
                emit durationChanged();
            } else if (name == QLatin1String("speed")) {
                m_speed = value;
                emit speedChanged();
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
