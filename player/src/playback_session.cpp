#include "playback_session.h"

#include "emby_api.h"
#include "mpv_player.h"
#include "online_subtitle_contract.h"
#include "playback_contract.h"
#include "playlist_model.h"
#include "render_contract.h"
#include "track_controller.h"

#include <QCoreApplication>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QStandardPaths>
#include <QTextStream>
#include <QTimer>

#include <cstdio>

namespace seal {

namespace {

// mpv_end_file_reason values (mpv/client.h).
constexpr int kEndFileEof = 0;
constexpr int kEndFileError = 4;
constexpr int kEndFileRedirect = 5;

// PlaybackSession lives in namespace seal, so tr() would use the fully
// qualified "seal::PlaybackSession" context. The .ts files use the short
// name, so pin it explicitly to keep both locales working.
const char kNoDirectSource[] =
    "服务器未提供可直连的原始文件；本播放器已禁用转码，请在 Emby 服务端检查该媒体的直连权限或原始文件可用性";
QString noDirectSourceError() {
    return QCoreApplication::translate("PlaybackSession", kNoDirectSource);
}

// The reference player re-issues the load up to this many times when a file
// ends abnormally (network hiccup) before giving up.
constexpr int kMaxLoadFailures = 5;

// A slow 4K / Dolby Vision file can legitimately take a few seconds, but a
// player that has produced no first frame after this long is stuck. The
// watchdog only reports: a late fileLoaded() clears the message, so a false
// positive is harmless. It never reloads, exits or touches an mpv option.
constexpr int kLoadWatchdogMs = 15000;

// mpv's end-file reason, as seen by this class (the constants above). Keep the
// raw number in the text when it is outside the mapped set: the diagnostic log
// must never silently relabel an unknown reason.
QString endFileReasonName(int reason) {
    // mpv_end_file_reason: EOF=0, STOP=2, QUIT=3, ERROR=4, REDIRECT=5.
    // endFileReasonString() is the authoritative mapping shared with the
    // stdout protocol; keep the raw number for anything mpv adds later.
    const QString name = endFileReasonString(reason);
    if (name != QLatin1String("unknown")) return name;
    return QStringLiteral("code:") + QString::number(reason);
}

// The content-driven default decoder: buildPlaybackMpvOptions() appends the
// rendering policy last, so a *pure* Dolby Vision stream overrides the user's
// hardwareDecode preference with hwdec=no. Reading the same list keeps the
// diagnostic line honest without duplicating that decision. A runtime HW/SW
// override is layered on top by PlaybackSession::applyDecodeMode().
QString effectiveHwdec(const QJsonObject& options,
                       const QJsonObject& mediaSource) {
    QString hwdec = QStringLiteral("auto-safe");
    for (const MpvOption& option :
         buildPlaybackMpvOptions(options, mediaSource)) {
        if (option.name == QLatin1String("hwdec")) {
            hwdec = option.value.toString();
        }
    }
    return hwdec;
}

QJsonObject findEpisode(const QJsonArray& episodes, const QString& itemId) {
    for (const QJsonValue& v : episodes) {
        const QJsonObject o = v.toObject();
        if (o.value(QStringLiteral("Id")).toString() == itemId) return o;
    }
    return {};
}

} // namespace

PlaybackSession::PlaybackSession(StartupData startup, QObject* parent)
    : QObject(parent),
      m_startup(std::move(startup)),
      m_reporter(std::make_unique<ShellReporter>()),
      m_stream(m_startup.config.embyServerUrl, m_startup.config.accessToken,
               m_startup.config.deviceId) {
    m_startSeconds =
        static_cast<double>(m_startup.startPositionTicks()) / 10000000.0;
    const QJsonObject options = m_startup.playbackOptions;
    m_startFullscreen =
        options.value(QStringLiteral("startFullscreen")).toBool(false);
    m_seekForwardSeconds =
        qBound(1, options.value(QStringLiteral("seekForwardSeconds")).toInt(10),
               300);
    m_seekBackwardSeconds =
        qBound(1,
               options.value(QStringLiteral("seekBackwardSeconds")).toInt(10),
               300);
    m_holdSpeed =
        qBound(1.0, options.value(QStringLiteral("holdSpeed")).toDouble(2.0),
               8.0);
    m_subtitleFontSize =
        qBound(20,
               options.value(QStringLiteral("subtitleFontSize")).toInt(40),
               100);
    m_volumeMax =
        qBound(100, options.value(QStringLiteral("volumeMax")).toInt(150), 200);
    // A custom `volume-max` in extraMpvOptions (documented example) wins.
    const QJsonValue customMax = options.value(QStringLiteral("extraMpvOptions"))
                                     .toObject()
                                     .value(QStringLiteral("volume-max"));
    if (!customMax.isUndefined()) {
        const int value = customMax.toVariant().toInt();
        if (value >= 100 && value <= 300) m_volumeMax = value;
    }
    m_sources = m_startup.mediaSources();
    m_source = EmbyStream::pickSource(m_sources, m_startup.mediaSourceId());
    if (m_source.isEmpty()) {
        m_error = QStringLiteral("playbackData has no usable MediaSources.");
        PlaybackError diagnostic = makePlaybackError();
        diagnostic.stage = QStringLiteral("url-build");
        diagnostic.code = QStringLiteral("no_direct_source");
        diagnostic.message = noDirectSourceError();
        emitPlaybackError(diagnostic);
        return;
    }
    m_sourceId = m_source.value(QStringLiteral("Id")).toString();

    // The initial item: prefer the full DTO shipped as playbackData.Item, then
    // the matching entry of Episodes; otherwise synthesize from ItemId / Title.
    m_item = m_startup.item();
    if (m_item.isEmpty()) {
        m_item = findEpisode(m_startup.episodes(), m_startup.itemId());
    }
    if (m_item.isEmpty()) {
        m_item.insert(QStringLiteral("Id"), m_startup.itemId());
        m_item.insert(QStringLiteral("Name"), m_startup.title());
    }

    // Direct link policies (reference: strm直链播放 / 电视直播直链播放).
    m_urlPolicy.strmDirectLink =
        options.value(QStringLiteral("strmDirectLinkPlay")).toBool(false);
    m_urlPolicy.tvChannelDirectLink =
        options.value(QStringLiteral("tvChannelDirectLinkPlay")).toBool(false);
    m_urlPolicy.liveChannel =
        m_item.value(QStringLiteral("Type")).toString() ==
        QStringLiteral("TvChannel");
    // 永不转码：普通影音库置 true（无直连时强制 Static=true 原始文件）；
    // 直播保留现状，置 false。
    m_urlPolicy.forceDirectPlay = !m_urlPolicy.liveChannel;
    m_urlPolicy.playSessionId = m_startup.playSessionId();
    m_urlPolicy.startSeconds = m_startSeconds;

    m_url = m_stream.buildPlaybackUrl(m_startup.itemId(), m_source,
                                      &m_playMethod, m_urlPolicy);
    if (m_url.isEmpty()) {
        m_error = QStringLiteral("could not build a playback URL.");
        PlaybackError diagnostic = makePlaybackError();
        diagnostic.stage = QStringLiteral("url-build");
        diagnostic.code = QStringLiteral("url_build_failed");
        diagnostic.message =
            QStringLiteral("无法为媒体构造播放地址；详情见诊断日志。");
        emitPlaybackError(diagnostic);
        return;
    }
    m_pendingTracks = initialTrackSelection(m_source, options);

    m_playlist = new PlaylistModel(this);
    m_playlist->setItems(m_startup.episodes());
    m_playlist->setCurrentItem(m_item);

    setupApi();
    m_valid = true;
}

void PlaybackSession::setupApi() {
    m_routeId = m_startup.config.selectedRouteId;
    EmbyApi::Config config;
    config.serverUrl = m_startup.config.embyServerUrl;
    config.userId = m_startup.config.embyUserId;
    config.accessToken = m_startup.config.accessToken;
    config.deviceId = m_startup.config.deviceId;
    config.httpProxy =
        m_startup.playbackOptions.value(QStringLiteral("httpProxy")).toString();
    config.ignoreCertificateErrors =
        m_startup.playbackOptions.value(QStringLiteral("ignoreCertificateErrors"))
            .toBool(false);
    config.http2Enabled =
        m_startup.playbackOptions.value(QStringLiteral("http2")).toBool(true);
    m_api = new EmbyApi(config, this);
    EmbyApi* api = m_api;
    m_playlist->setImageUrlResolver(
        [api](const QString& itemId, const QString& tag) {
            return api->imageUrl(itemId, QStringLiteral("Primary"), tag, 320,
                                 180);
        });
}

QVariantMap PlaybackSession::windowGeometry() const {
    const QJsonObject g =
        m_startup.playbackOptions.value(QStringLiteral("windowGeometry"))
            .toObject();
    return QVariantMap{
        {QStringLiteral("x"), g.value(QStringLiteral("x")).toInt(0)},
        {QStringLiteral("y"), g.value(QStringLiteral("y")).toInt(0)},
        {QStringLiteral("width"), g.value(QStringLiteral("width")).toInt(0)},
        {QStringLiteral("height"), g.value(QStringLiteral("height")).toInt(0)},
        {QStringLiteral("maximized"),
         g.value(QStringLiteral("maximized")).toBool(false)},
    };
}

void PlaybackSession::reportWindow(int x, int y, int width, int height,
                                   bool maximized) {
    if (width <= 0 || height <= 0) return;
    m_reporter->reportWindowChanged(x, y, width, height, maximized);
}

QVariantList PlaybackSession::sources() const {
    QVariantList out;
    for (const QJsonValue& v : m_sources) {
        const QJsonObject source = v.toObject();
        const MediaSourceLabel label = mediaSourceLabel(source);
        out.push_back(QVariantMap{
            {QStringLiteral("id"), source.value(QStringLiteral("Id")).toString()},
            {QStringLiteral("title"), label.title},
            {QStringLiteral("detail"), label.detail},
        });
    }
    return out;
}

QVariantList PlaybackSession::serverRoutes() const {
    QVariantList out;
    for (const QJsonValue& v : m_startup.config.serverRoutes) {
        const QJsonObject route = v.toObject();
        out.push_back(QVariantMap{
            {QStringLiteral("id"), route.value(QStringLiteral("id")).toString()},
            {QStringLiteral("name"),
             route.value(QStringLiteral("name")).toString()},
            {QStringLiteral("url"), route.value(QStringLiteral("url")).toString()},
        });
    }
    return out;
}

void PlaybackSession::switchRoute(int index) {
    const QJsonArray routes = m_startup.config.serverRoutes;
    if (index < 0 || index >= routes.size() || m_player == nullptr ||
        m_api == nullptr || m_switching) {
        return;
    }
    const QJsonObject route = routes.at(index).toObject();
    const QString id = route.value(QStringLiteral("id")).toString();
    const QString url = route.value(QStringLiteral("url")).toString().trimmed();
    if (url.isEmpty() || id == m_routeId) return;

    // Defer committing the route (URLs, currentRouteId and the route-changed
    // event) until the PlaybackInfo negotiation succeeds. route-changed is
    // then always immediately followed by beginItem()'s item-changed, as
    // docs/protocol.md §2.3 / §3.2 require. negotiate() re-points the API
    // base now (PlaybackInfo must hit the new route) and rolls it back on
    // failure; on success it commits the rest of the state change before
    // beginItem() so the stream is rebuilt against the new server.
    negotiate(m_item, m_sourceId, m_player->position(), id, url);
}

QVariantList PlaybackSession::chapters() const {
    QVariantList out;
    for (const QJsonValue& v : m_item.value(QStringLiteral("Chapters")).toArray()) {
        const QJsonObject chapter = v.toObject();
        const QString marker =
            chapter.value(QStringLiteral("MarkerType")).toString();
        // Emby 4.8+ emits IntroStart/IntroEnd/CreditsStart marker chapters
        // alongside real chapters; those drive skip-intro, not navigation.
        if (!marker.isEmpty() && marker != QStringLiteral("Chapter")) continue;
        const double seconds =
            chapter.value(QStringLiteral("StartPositionTicks")).toDouble(0.0) /
            10000000.0;
        out.push_back(QVariantMap{
            {QStringLiteral("name"),
             chapter.value(QStringLiteral("Name")).toString()},
            {QStringLiteral("seconds"), seconds},
        });
    }
    return out;
}

void PlaybackSession::seekPreviousChapter() {
    if (m_player == nullptr) return;
    const QVariantList list = chapters();
    if (list.isEmpty()) {
        m_player->seekChapter(-1);
        return;
    }
    // Go to the start of the current chapter unless we are within its first
    // 3 s, in which case go to the previous one (media-player convention).
    const double position = m_player->position();
    double target = 0.0;
    for (const QVariant& v : list) {
        const double start = v.toMap().value(QStringLiteral("seconds")).toDouble();
        if (start < position - 3.0) target = start;
    }
    m_player->seekAbsolute(target);
}

void PlaybackSession::seekNextChapter() {
    if (m_player == nullptr) return;
    const QVariantList list = chapters();
    if (list.isEmpty()) {
        m_player->seekChapter(1);
        return;
    }
    const double position = m_player->position();
    for (const QVariant& v : list) {
        const double start = v.toMap().value(QStringLiteral("seconds")).toDouble();
        if (start > position + 0.5) {
            m_player->seekAbsolute(start);
            return;
        }
    }
    if (m_playlist != nullptr && m_playlist->hasNext()) playNext();
}

QString PlaybackSession::mediaTitle() const {
    const QString title = itemDisplayTitle(m_item);
    return title.isEmpty() ? m_startup.title() : title;
}

QString PlaybackSession::seriesName() const {
    return m_item.value(QStringLiteral("SeriesName")).toString();
}

QString PlaybackSession::episodeTitle() const {
    if (m_item.value(QStringLiteral("Type")).toString() ==
        QStringLiteral("Episode")) {
        return playlistRowTitle(m_item);
    }
    return m_item.value(QStringLiteral("Name")).toString();
}

void PlaybackSession::attachPlayer(MpvPlayer* player) {
    if (player == nullptr || m_player != nullptr) return;
    m_player = player;

    player->applyPlaybackOptions(m_startup.playbackOptions, m_source);
    // Establish the visible HW/SW state from the content default. This is the
    // single place that owns the effective hwdec from now on.
    applyDecodeMode();
    applyAuthHeader();
    // No script injection: MpvPlayer forwards its event queue to the same
    // ShellReporter this session owns (installed by main() before QML loads).

    m_tracks = new TrackController(player, m_stream, m_startup.itemId(),
                                   m_sourceId, this);
    m_tracks->loadFromSource(m_source);
    m_subtitleStyle = new SubtitleStyleController(
        player, SubtitleStyle::fromOptions(m_startup.playbackOptions), this);
    m_subtitleStyle->loadFontDirectory(
        m_startup.playbackOptions.value(QStringLiteral("subFontsDir"))
            .toString());
    QObject::connect(m_subtitleStyle, &SubtitleStyleController::saveRequested,
                     this, [this](const QJsonObject& options) {
                         m_reporter->reportSettingsChanged(options);
                     });

    auto emitTrackEvent = [this](const QString& eventName, int embyIndex) {
        m_reporter->reportTrack(eventName, embyIndex);
    };
    QObject::connect(
        m_tracks, &TrackController::audioTrackChanged, this,
        [emitTrackEvent](int index) {
            emitTrackEvent(QStringLiteral("audio-track"), index);
        });
    QObject::connect(
        m_tracks, &TrackController::subtitleTrackChanged, this,
        [emitTrackEvent](int index) {
            emitTrackEvent(QStringLiteral("subtitle-track"), index);
        });
    QObject::connect(
        m_tracks, &TrackController::secondarySubtitleTrackChanged, this,
        [emitTrackEvent](int index) {
            emitTrackEvent(QStringLiteral("secondary-subtitle-track"), index);
        });

    // Mid-play stall watchdog: report-only, like the load watchdog.
    m_stallTimer = new QTimer(this);
    m_stallTimer->setSingleShot(true);
    m_stallTimer->setInterval(kLoadWatchdogMs);
    QObject::connect(m_stallTimer, &QTimer::timeout, this,
                     [this]() { reportStall(); });
    QObject::connect(player, &MpvPlayer::positionChanged, this, [this]() {
        if (!m_playbackStarted && m_player != nullptr &&
            !m_player->buffering() &&
            m_player->position() > m_loadStartSeconds + 0.5) {
            m_playbackStarted = true;
        }
    });
    QObject::connect(player, &MpvPlayer::bufferingChanged, this, [this]() {
        if (m_player == nullptr) return;
        if (m_player->buffering()) {
            if (m_playbackStarted && !m_switching) m_stallTimer->start();
            return;
        }
        m_stallTimer->stop();
        if (m_stallReported) {
            m_stallReported = false;
            setLastError({});
        }
    });

    // Apply the pending audio/subtitle selection once each file loads.
    QObject::connect(player, &MpvPlayer::fileLoaded, this, [this]() {
        m_loadFailures = 0;
        // A first frame arrived: drop any load-timeout / failed-load message
        // from a previous attempt so the error bar does not linger.
        setLastError({});
        m_tracks->applyDefaults(m_pendingTracks.audioStreamIndex,
                                m_pendingTracks.subtitleStreamIndex,
                                m_pendingTracks.secondarySubtitleStreamIndex);
    });

    QObject::connect(player, &MpvPlayer::endReached, this,
                     &PlaybackSession::onEndFile);
    // keep-open=yes holds the last frame instead of unloading, so end of file
    // surfaces as eof-reached rather than an END_FILE event.
    QObject::connect(player, &MpvPlayer::eofReached, this,
                     [this]() { onEndFile(kEndFileEof, 0); });

    // Intro / outro skipping: shell-wide mode + per-series manual config.
    const QJsonObject options = m_startup.playbackOptions;
    SkipController::Mode mode = SkipController::ModeOff;
    const QString modeName =
        options.value(QStringLiteral("introSkipMode")).toString();
    if (modeName == QLatin1String("autoSkip")) {
        mode = SkipController::ModeAutoSkip;
    } else if (modeName == QLatin1String("showButton")) {
        mode = SkipController::ModeShowButton;
    } else if (modeName.isEmpty() &&
               options.value(QStringLiteral("autoSkipIntro")).toBool(false)) {
        mode = SkipController::ModeAutoSkip; // pre-v3 payloads
    }
    const QString configDir =
        QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(configDir);
    m_skip = new SkipController(
        this, player,
        QDir(configDir).filePath(QStringLiteral("skip_intro_outro.ini")), mode,
        this);
    // The payload may still carry the legacy explicit intro range; fold it in
    // as chapter markers when the item itself has none.
    if (!m_item.contains(QStringLiteral("Chapters"))) {
        const IntroSkipRange legacy = introSkipRangeFromOptions(options);
        if (legacy.isValid()) {
            m_item.insert(
                QStringLiteral("Chapters"),
                QJsonArray{
                    QJsonObject{{QStringLiteral("MarkerType"),
                                 QStringLiteral("IntroStart")},
                                {QStringLiteral("StartPositionTicks"),
                                 legacy.startSeconds * 10000000.0}},
                    QJsonObject{{QStringLiteral("MarkerType"),
                                 QStringLiteral("IntroEnd")},
                                {QStringLiteral("StartPositionTicks"),
                                 legacy.endSeconds * 10000000.0}},
                });
        }
    }
    m_skip->setItem(m_item);

    // Volume: ceiling + last level; report changes so the shell remembers them.
    player->setMpvProperty(QStringLiteral("volume-max"), m_volumeMax);
    const int initialVolume =
        qBound(0, options.value(QStringLiteral("volume")).toInt(100), m_volumeMax);
    player->setVolume(initialVolume);
    m_lastReportedVolume = initialVolume;
    auto* volumeTimer = new QTimer(this);
    volumeTimer->setSingleShot(true);
    volumeTimer->setInterval(800);
    QObject::connect(volumeTimer, &QTimer::timeout, this, [this, player]() {
        if (player->volume() == m_lastReportedVolume) return;
        m_lastReportedVolume = player->volume();
        m_reporter->reportSettingsChanged(
            QJsonObject{{QStringLiteral("volume"), m_lastReportedVolume}});
    });
    QObject::connect(player, &MpvPlayer::volumeChanged, volumeTimer,
                     qOverload<>(&QTimer::start));

    // Online subtitle search (reference: OnlineSubtitleManager). Credentials
    // come from the shell's playbackOptions.onlineSubtitles.
    {
        const QJsonObject online =
            options.value(QStringLiteral("onlineSubtitles")).toObject();
        OnlineSubtitleManager::Config config;
        config.openSubtitlesApiKey =
            online.value(QStringLiteral("openSubtitlesApiKey")).toString().trimmed();
        config.assrtToken =
            online.value(QStringLiteral("assrtToken")).toString().trimmed();
        config.httpProxy = options.value(QStringLiteral("httpProxy")).toString();
        config.ignoreCertificateErrors =
            options.value(QStringLiteral("ignoreCertificateErrors")).toBool(false);
        config.userAgent = QStringLiteral("sealPlayer v%1")
                               .arg(QCoreApplication::applicationVersion());
        config.downloadDir =
            QDir(QStandardPaths::writableLocation(QStandardPaths::TempLocation))
                .filePath(QStringLiteral("sealPlayer/subtitles"));
        config.settingsPath =
            QDir(configDir).filePath(QStringLiteral("online_subtitles.ini"));
        m_onlineSubtitles = new OnlineSubtitleManager(config, m_tracks, this);
    }

    // Danmaku (bullet comments). The dandanplay credentials live in the
    // player's own settings file, so the feature works without any shell
    // support; the shell only decides whether the button is shown.
    {
        DanmakuManager::Config config;
        config.httpProxy = options.value(QStringLiteral("httpProxy")).toString();
        config.ignoreCertificateErrors =
            options.value(QStringLiteral("ignoreCertificateErrors")).toBool(false);
        config.userAgent = QStringLiteral("sealPlayer v%1")
                               .arg(QCoreApplication::applicationVersion());
        config.settingsPath =
            QDir(configDir).filePath(QStringLiteral("danmu_config.ini"));
        m_danmaku = new DanmakuManager(config, this);
        if (!m_danmakuFile.isEmpty()) {
            m_danmaku->loadLocalFile(QUrl::fromLocalFile(m_danmakuFile));
        }
    }

    // All QML-facing controllers exist now.
    emit tracksChanged();

    // Baseline snapshot for the diagnostic log: the URL shape, the media
    // metadata that actually reached the player, and the render policy. It is
    // what makes "one film plays, another stalls" comparable after the fact.
    m_loadTimer.restart();
    PlaybackError started = makePlaybackError();
    started.stage = QStringLiteral("load");
    started.code = QStringLiteral("load_started");
    emitPlaybackError(started);

    loadCurrent(m_startSeconds);
    armLoadWatchdog();
    refreshEpisodes();
}

void PlaybackSession::refreshEpisodes() {
    const QString seriesId = m_item.value(QStringLiteral("SeriesId")).toString();
    if (seriesId.isEmpty() || m_api == nullptr) return;
    // Same as the reference player: always refresh the whole series so
    // auto-advance can cross season boundaries. The payload list stays in
    // place if the request fails.
    m_api->getEpisodes(seriesId, [this](const EmbyApi::Result& result) {
        if (!result.ok || result.array.isEmpty()) {
            QTextStream(stderr)
                << "sealPlayer-player: episodes refresh failed: "
                << result.error << '\n';
            return;
        }
        m_playlist->setItems(result.array);
        // Adopt the full DTO of the playing item (chapters, user data) if the
        // payload only carried a synthesized stub.
        const int index = m_playlist->currentIndex();
        if (index >= 0 && !m_item.contains(QStringLiteral("SeriesName"))) {
            m_item = m_playlist->itemAt(index);
            if (m_skip != nullptr) m_skip->setItem(m_item);
            emit itemChanged();
        }
    });
}

void PlaybackSession::playNext() {
    if (m_playlist == nullptr || !m_playlist->hasNext()) return;
    switchToItem(m_playlist->itemAt(m_playlist->currentIndex() + 1));
}

void PlaybackSession::playPrevious() {
    if (m_playlist == nullptr || !m_playlist->hasPrevious()) return;
    switchToItem(m_playlist->itemAt(m_playlist->currentIndex() - 1));
}

void PlaybackSession::playPlaylistIndex(int index) {
    if (m_playlist == nullptr) return;
    const QJsonObject item = m_playlist->itemAt(index);
    if (item.isEmpty()) return;
    if (item.value(QStringLiteral("Id")).toString() ==
        m_item.value(QStringLiteral("Id")).toString()) {
        return;
    }
    switchToItem(item);
}

void PlaybackSession::onEndFile(int reason, int error) {
    if (m_player == nullptr || m_switching) return;
    bool failure = false;
    if (reason == kEndFileEof) {
        // An "EOF" well before the known duration is a dropped connection,
        // not the end of the programme (reference player heuristic: < 90%).
        const double duration = m_player->duration();
        const double position = m_player->position();
        failure = duration > 0.0 && position < duration * 0.9;
    } else if (reason == kEndFileError ||
               (reason == kEndFileRedirect && error != 0)) {
        failure = true;
    } else {
        // stop (we replaced the file) / quit: nothing to do.
        return;
    }

    if (failure) {
        ++m_loadFailures;
        const bool giveUp = m_loadFailures > kMaxLoadFailures;

        // Structured, redacted reason for every failed attempt. Previously
        // this went only to stderr (in-memory in the shell, so invisible while
        // the process is still alive) and the user saw an endless spinner.
        PlaybackError diagnostic = makePlaybackError();
        diagnostic.stage = QStringLiteral("end-file");
        diagnostic.reason = endFileReasonName(reason);
        diagnostic.mpvError = QString::number(error);
        diagnostic.attempt = m_loadFailures;
        diagnostic.maxAttempts = kMaxLoadFailures;
        diagnostic.code =
            giveUp ? QStringLiteral("load_failed_giveup")
                   : (reason == kEndFileEof
                          ? QStringLiteral("end_file_eof_early")
                          : QStringLiteral("end_file_error"));
        diagnostic.message =
            QStringLiteral(
                "播放失败：%1（mpv 错误 %2），第 %3/%4 次；详情见诊断日志。")
                .arg(diagnostic.reason)
                .arg(error)
                .arg(m_loadFailures)
                .arg(kMaxLoadFailures);
        emitPlaybackError(diagnostic);
        setLastError(diagnostic.message);

        if (giveUp) {
            QTextStream(stderr)
                << "sealPlayer-player: giving up after " << kMaxLoadFailures
                << " failed loads (mpv error " << error << ")\n";
            QCoreApplication::exit(4);
            return;
        }
        QTextStream(stderr) << "sealPlayer-player: file ended unexpectedly "
                               "(reason " << reason << ", error " << error
                            << "), reloading (" << m_loadFailures << '/'
                            << kMaxLoadFailures << ")\n";
        applyAuthHeader();
        m_loadTimer.restart();
        loadCurrent(m_player->position());
        armLoadWatchdog();
        return;
    }

    if (m_playlist != nullptr && m_playlist->hasNext()) {
        playNext();
    } else {
        QCoreApplication::quit();
    }
}

void PlaybackSession::switchToItem(const QJsonObject& item) {
    // Resume where the user left this episode, if anywhere.
    const double resumeTicks = item.value(QStringLiteral("UserData"))
                                   .toObject()
                                   .value(QStringLiteral("PlaybackPositionTicks"))
                                   .toDouble(0.0);
    negotiate(item, QString(), resumeTicks / 10000000.0);
}

void PlaybackSession::reload() {
    if (m_player == nullptr || m_url.isEmpty()) return;
    applyAuthHeader();
    loadCurrent(m_player->position());
}

void PlaybackSession::switchSource(int index) {
    if (index < 0 || index >= m_sources.size() || m_player == nullptr) return;
    const QString sourceId =
        m_sources.at(index).toObject().value(QStringLiteral("Id")).toString();
    if (sourceId.isEmpty() || sourceId == m_sourceId) return;
    negotiate(m_item, sourceId, m_player->position());
}

/// POST PlaybackInfo for [item] (optionally pinned to [mediaSourceId]) and
/// start playing the negotiated source at [startSeconds].
void PlaybackSession::negotiate(const QJsonObject& item,
                                const QString& mediaSourceId,
                                double startSeconds, const QString& routeId,
                                const QString& routeUrl) {
    if (m_switching || m_api == nullptr || m_player == nullptr) return;
    const QString itemId = item.value(QStringLiteral("Id")).toString();
    if (itemId.isEmpty()) return;
    setSwitching(true);
    setLastError({});

    const bool routeSwitch = !routeUrl.isEmpty();
    // m_stream is only re-pointed on success, so this is still the committed
    // server URL and is what we restore on failure.
    const QString previousServerUrl = m_stream.serverUrl();
    if (routeSwitch) {
        // The new PlaybackInfo must be posted to the new route.
        m_api->setServerUrl(routeUrl);
    }

    QJsonObject request;
    if (startSeconds > 0.0) {
        request.insert(QStringLiteral("StartTimeTicks"),
                       static_cast<double>(
                           static_cast<qint64>(startSeconds * 10000000.0)));
    }
    if (!mediaSourceId.isEmpty()) {
        request.insert(QStringLiteral("MediaSourceId"), mediaSourceId);
    }
    // Live-TV isolation: channels keep server-side transcoding / live streams
    // by explicitly overriding the default false through the request-merge
    // loop in emby_api.cpp. Ordinary library items leave the field out.
    if (m_urlPolicy.liveChannel ||
        item.value(QStringLiteral("Type")).toString() ==
            QStringLiteral("TvChannel")) {
        request.insert(QStringLiteral("EnableTranscoding"), true);
    }
    m_api->postPlaybackInfo(
        itemId, m_startup.config.deviceProfile, request,
        [this, item, mediaSourceId, startSeconds, routeId, routeUrl,
         routeSwitch, previousServerUrl](const EmbyApi::Result& result) {
            setSwitching(false);

            // Any failure rolls the API base back to the still-committed
            // server. Because the route was never announced, no dangling
            // route-changed (without a following item-changed) is emitted.
            const auto fail = [this, routeSwitch, previousServerUrl](
                                  const QString& message,
                                  const QString& code) {
                if (routeSwitch) {
                    m_api->setServerUrl(previousServerUrl);
                }
                setLastError(message);
                PlaybackError diagnostic = makePlaybackError();
                diagnostic.stage = QStringLiteral("playback-info");
                diagnostic.code = code;
                diagnostic.message = message;
                emitPlaybackError(diagnostic);
            };
            if (!result.ok) {
                fail(QStringLiteral("PlaybackInfo failed: %1").arg(result.error),
                     QStringLiteral("playback_info_failed"));
                return;
            }
            QJsonArray sources =
                result.object.value(QStringLiteral("MediaSources")).toArray();
            if (sources.isEmpty()) {
                // 永不转码：PlaybackInfo 未返回可直连源时，回退到启动 payload
                // 里已有的全部 MediaSources，交给 buildPlaybackUrl 强制
                // Static=true 拉原始文件。
                sources = m_sources;
            }
            if (sources.isEmpty()) {
                fail(noDirectSourceError(),
                     QStringLiteral("no_direct_source"));
                return;
            }
            const QJsonObject options = m_startup.playbackOptions;
            const QJsonObject source =
                mediaSourceId.isEmpty()
                    ? preferredMediaSource(
                          sources,
                          options.value(QStringLiteral("preferredVersions"))
                              .toString())
                    : EmbyStream::pickSource(sources, mediaSourceId);
            // A version switch keeps the full list; a new item gets its own.
            const QString currentItemId =
                m_item.value(QStringLiteral("Id")).toString();
            if (item.value(QStringLiteral("Id")).toString() != currentItemId ||
                sources.size() > 1) {
                m_sources = sources;
            }
            if (routeSwitch) {
                // Commit the route only now: route-changed must be paired
                // with the item-changed emitted by beginItem() below.
                m_routeId = routeId;
                m_stream.setServerUrl(routeUrl);
                m_tracks->setServerUrl(routeUrl);
                m_playlist->setImageUrlResolver(
                    [api = m_api](const QString& imageItemId,
                                  const QString& tag) {
                        return api->imageUrl(imageItemId,
                                             QStringLiteral("Primary"), tag,
                                             320, 180);
                    });
                emit routeChanged();
                m_reporter->reportRouteChanged(routeId, routeUrl);
            }
            beginItem(item, source,
                      result.object.value(QStringLiteral("PlaySessionId"))
                          .toString(),
                      startSeconds, preferredTrackSelection(source, options),
                      /*announce=*/true);
        });
}

void PlaybackSession::beginItem(const QJsonObject& item,
                                const QJsonObject& source,
                                const QString& playSessionId,
                                double startSeconds,
                                const InitialTrackSelection& selection,
                                bool announce) {
    const QString itemId = item.value(QStringLiteral("Id")).toString();
    QString playMethod;
    // 永不转码：给自拼 Static URL 补上本次会话与起点（切集 / 切源后生效）。
    PlaybackUrlPolicy policy = m_urlPolicy;
    policy.playSessionId = playSessionId;
    policy.startSeconds = startSeconds;
    const QString url =
        m_stream.buildPlaybackUrl(itemId, source, &playMethod, policy);
    if (url.isEmpty()) {
        setLastError(noDirectSourceError());
        PlaybackError diagnostic = makePlaybackError();
        diagnostic.stage = QStringLiteral("playback-info");
        diagnostic.code = QStringLiteral("url_build_failed");
        diagnostic.message = noDirectSourceError();
        emitPlaybackError(diagnostic);
        return;
    }
    m_item = item;
    m_source = source;
    m_sourceId = source.value(QStringLiteral("Id")).toString();
    m_url = url;
    m_playMethod = playMethod;
    m_pendingTracks = selection;
    m_loadFailures = 0;
    if (m_skip != nullptr) m_skip->setItem(item);

    // The new video may have a different dynamic range (SDR / HDR / Dolby
    // Vision), so the rendering policy is re-applied before it is loaded.
    // applyRenderOptions() only emits hwdec for pure-DV software decoding;
    // applyDecodeMode() always sets the effective value, which also fixes the
    // old sticky hwdec=no when switching from a pure-DV item to an SDR one,
    // and keeps a user HW/SW choice across episodes/versions.
    if (m_player != nullptr) {
        m_player->applyRenderOptions(m_startup.playbackOptions, m_source);
    }
    applyDecodeMode();

    m_tracks->retarget(itemId, m_sourceId, source);
    m_playlist->setCurrentItem(item);
    emit itemChanged();
    emit sourcesChanged();

    if (announce) {
        ItemChange change;
        change.itemId = itemId;
        change.mediaSourceId = m_sourceId;
        change.playSessionId = playSessionId;
        change.playMethod = playMethod;
        const QJsonValue runTime = source.value(QStringLiteral("RunTimeTicks"));
        change.runTimeTicks = static_cast<qint64>(
            (runTime.isDouble() ? runTime
                                : item.value(QStringLiteral("RunTimeTicks")))
                .toDouble(0.0));
        change.audioStreamIndex = selection.audioStreamIndex;
        change.subtitleStreamIndex = selection.subtitleStreamIndex;
        m_reporter->reportItemChanged(change);
    }
    applyAuthHeader();
    m_loadTimer.restart();
    PlaybackError started = makePlaybackError();
    started.stage = QStringLiteral("load");
    started.code = QStringLiteral("load_started");
    emitPlaybackError(started);
    loadCurrent(startSeconds);
    armLoadWatchdog();
}

/// Loads m_url. An mp4-family source also opens the same URL a second time
/// for its audio, so video and audio are each read sequentially instead of
/// one connection hopping across the interleave gap with a new HTTP Range
/// request per hop (docs/troubleshooting.md, "交错 mp4").
void PlaybackSession::loadCurrent(double startSeconds) {
    if (m_player == nullptr) return;
    const int splitAudio = splitAudioConnectionTrackCount(m_source);
    if (m_tracks != nullptr) m_tracks->setSplitAudioTrackCount(splitAudio);
    m_loadStartSeconds = startSeconds;
    m_playbackStarted = false;
    m_stallReported = false;
    if (m_stallTimer != nullptr) m_stallTimer->stop();
    m_player->loadFile(m_url, startSeconds,
                       splitAudio > 0 ? m_url : QString());
}

/// The Emby token is only sent to the Emby server: a direct link (a `.strm`
/// file, a live-TV channel) can point at another host, which must not see
/// the token.
void PlaybackSession::applyAuthHeader() {
    if (m_player == nullptr) return;
    m_player->setHttpHeaderFields(m_stream.httpHeaderFieldsFor(m_url));
}

void PlaybackSession::setSwitching(bool switching) {
    if (m_switching == switching) return;
    m_switching = switching;
    emit switchingChanged();
}

void PlaybackSession::setLastError(const QString& error) {
    if (m_lastError == error) return;
    m_lastError = error;
    emit lastErrorChanged();
}

PlaybackError PlaybackSession::makePlaybackError() const {
    PlaybackError error;
    error.url = m_url;
    error.itemId = m_startup.itemId();
    error.mediaSourceId = m_sourceId;
    error.container = m_source.value(QStringLiteral("Container")).toString();
    error.playMethod = m_playMethod;
    error.displayKind = displayKindLabel(detectDisplayKind(m_source));
    error.doviSoftwareDecode =
        RenderPreferences::fromOptions(m_startup.playbackOptions)
            .doviSoftwareDecode;
    // Reflect what is actually applied to mpv (including a runtime HW/SW
    // override), not just the content-driven default.
    error.hwdec = m_hwdec;
    error.video = videoDiagnostics(m_source);
    error.maxAttempts = kMaxLoadFailures;
    error.elapsedMs = m_loadTimer.isValid() ? m_loadTimer.elapsed() : 0;
    if (m_player != nullptr) {
        error.timePos = m_player->position();
        error.duration = m_player->duration();
    }
    return error;
}

void PlaybackSession::emitPlaybackError(const PlaybackError& error) {
    PlaybackError safe = error;
    safe.url = redactUrl(safe.url);
    safe.message = redactUrl(safe.message);
    m_reporter->reportPlaybackError(safe);
}

void PlaybackSession::armLoadWatchdog() {
    QTimer::singleShot(kLoadWatchdogMs, this, [this]() {
        if (m_player == nullptr || m_switching) return;
        // A newer loadFile() restarted the clock: this timeout is stale.
        if (!m_loadTimer.isValid() ||
            m_loadTimer.elapsed() < kLoadWatchdogMs - 250) {
            return;
        }
        if (!m_player->loading() && !m_player->buffering()) return;
        // Playback already started: a paused-for-cache now is a mid-play
        // stall, reported by reportStall() with its own wording.
        if (m_playbackStarted) return;

        PlaybackError diagnostic = makePlaybackError();
        const bool stalledOnCache = m_player->buffering();
        diagnostic.stage =
            stalledOnCache ? QStringLiteral("buffer") : QStringLiteral("load");
        diagnostic.code = stalledOnCache
                              ? QStringLiteral("buffer_timeout")
                              : QStringLiteral("load_timeout");
        diagnostic.message =
            QStringLiteral(
                "加载超时：%1 秒内未开始播放（%2，%3）；详情见诊断日志。")
                .arg(kLoadWatchdogMs / 1000)
                .arg(stalledOnCache ? QStringLiteral("正在缓冲")
                                    : QStringLiteral("正在加载"))
                .arg(diagnostic.displayKind);
        emitPlaybackError(diagnostic);
        setLastError(diagnostic.message);
        // Observation only: no reload, no exit, no mpv option change.
        // fileLoaded() clears the message if the file does arrive later.
    });
}

void PlaybackSession::reportStall() {
    if (m_player == nullptr || m_switching || !m_player->buffering()) return;
    PlaybackError diagnostic = makePlaybackError();
    diagnostic.stage = QStringLiteral("buffer");
    diagnostic.code = QStringLiteral("stall_timeout");
    diagnostic.message = stallTimeoutMessage(diagnostic.timePos,
                                             kLoadWatchdogMs / 1000,
                                             diagnostic.displayKind);
    emitPlaybackError(diagnostic);
    setLastError(diagnostic.message);
    m_stallReported = true;
}

QString PlaybackSession::subtitleSearchKeyword() const {
    return seal::subtitleSearchKeyword(m_item);
}

QString PlaybackSession::danmakuSearchKeyword() const {
    return seal::danmakuSearchKeyword(m_item);
}

QString PlaybackSession::danmakuFileName() const {
    return seal::danmakuFileName(m_item);
}

QString PlaybackSession::videoDisplayKind() const {
    return displayKindLabel(detectDisplayKind(m_source));
}

QString PlaybackSession::defaultHwdec() const {
    if (m_decodeOverride == DecodeOverride::Software) {
        return QStringLiteral("no");
    }
    if (m_decodeOverride == DecodeOverride::Hardware) {
        // Ignore the pure-DV software override but keep the user's decoder
        // choice when it is one of the supported hardware modes.
        const QString user =
            m_startup.playbackOptions.value(QStringLiteral("hardwareDecode"))
                .toString();
        if (!user.isEmpty() && user != QLatin1String("no")) return user;
        return QStringLiteral("auto-safe");
    }
    return effectiveHwdec(m_startup.playbackOptions, m_source);
}

QString PlaybackSession::decodeMode() const {
    return m_hwdec == QLatin1String("no") ? QStringLiteral("SW")
                                          : QStringLiteral("HW");
}

void PlaybackSession::applyDecodeMode() {
    m_hwdec = defaultHwdec();
    if (m_player != nullptr) {
        m_player->setHwdec(m_hwdec);
    }
    emit decodeModeChanged();
}

void PlaybackSession::toggleDecodeMode() {
    // Flip relative to what is on screen, not to the content default: after
    // one toggle the user always lands on the other decoder.
    const bool software = decodeMode() == QLatin1String("SW");
    m_decodeOverride =
        software ? DecodeOverride::Hardware : DecodeOverride::Software;
    applyDecodeMode();
}

} // namespace seal
