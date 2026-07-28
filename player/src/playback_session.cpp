#include "playback_session.h"

#include "mpv_player.h"
#include "playback_contract.h"
#include "track_controller.h"

#include <QJsonArray>

#include <cstdio>

namespace seal {

PlaybackSession::PlaybackSession(StartupData startup, QString reporterScriptPath,
                                 QObject* parent)
    : QObject(parent),
      m_startup(std::move(startup)),
      m_reporterScriptPath(std::move(reporterScriptPath)),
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
    m_autoSkipIntro =
        options.value(QStringLiteral("autoSkipIntro")).toBool(false);
    m_introRange = introSkipRangeFromOptions(options);

    const QJsonArray sources = m_startup.mediaSources();
    m_source = EmbyStream::pickSource(sources, m_startup.mediaSourceId());
    if (m_source.isEmpty()) {
        m_error = QStringLiteral("playbackData has no usable MediaSources.");
        return;
    }
    m_sourceId = m_source.value(QStringLiteral("Id")).toString();

    m_url = m_stream.buildPlaybackUrl(m_startup.itemId(), m_source,
                                      &m_playMethod);
    if (m_url.isEmpty()) {
        m_error = QStringLiteral("could not build a playback URL.");
        return;
    }
    m_valid = true;
}

void PlaybackSession::attachPlayer(MpvPlayer* player) {
    if (player == nullptr || m_player != nullptr) return;
    m_player = player;

    player->applyPlaybackOptions(m_startup.playbackOptions);
    player->setHttpHeaderFields(m_stream.httpHeaderFields());
    player->loadReporterScript(m_reporterScriptPath);

    m_tracks = new TrackController(player, m_stream, m_startup.itemId(),
                                   m_sourceId, this);
    m_tracks->loadFromSource(m_source);
    emit tracksChanged();

    auto emitTrackEvent = [](const QString& eventName, int embyIndex) {
        const QByteArray line = trackEventLine(eventName, embyIndex);
        fwrite(line.constData(), 1, static_cast<size_t>(line.size()), stdout);
        fflush(stdout);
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

    // Apply the source's default audio/subtitle selection once the file loads.
    const QJsonObject source = m_source;
    const QJsonObject options = m_startup.playbackOptions;
    TrackController* tracks = m_tracks;
    QObject::connect(
        player, &MpvPlayer::fileLoaded, tracks, [tracks, source, options]() {
            const InitialTrackSelection selection =
                initialTrackSelection(source, options);
            tracks->applyDefaults(selection.audioStreamIndex,
                                  selection.subtitleStreamIndex,
                                  selection.secondarySubtitleStreamIndex);
        });

    if (m_autoSkipIntro && m_introRange.isValid()) {
        QObject::connect(player, &MpvPlayer::positionChanged, this,
                         [this, player]() {
                             const double position = player->position();
                             if (shouldSkipIntro(m_introRange, position,
                                                 m_introSkipped)) {
                                 m_introSkipped = true;
                                 player->seekAbsolute(m_introRange.endSeconds);
                             }
                         });
    }

    player->loadFile(m_url, m_startSeconds);
}

} // namespace seal
