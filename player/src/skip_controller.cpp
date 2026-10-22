#include "skip_controller.h"

#include "mpv_player.h"
#include "playback_contract.h"
#include "playback_session.h"

#include <QJsonArray>
#include <QSettings>
#include <QTimer>

namespace seal {

namespace {

constexpr int kTickMs = 100;

} // namespace

SkipController::SkipController(PlaybackSession* session, MpvPlayer* player,
                               const QString& configPath, Mode shellMode,
                               QObject* parent)
    : QObject(parent),
      m_session(session),
      m_player(player),
      m_configPath(configPath),
      m_shellMode(shellMode),
      m_timer(new QTimer(this)) {
    m_timer->setInterval(kTickMs);
    QObject::connect(m_timer, &QTimer::timeout, this, &SkipController::onTick);
    QObject::connect(player, &MpvPlayer::positionChanged, this,
                     &SkipController::onPositionChanged);
    QObject::connect(player, &MpvPlayer::fileLoaded, this, [this]() {
        m_introHandled = false;
        m_outroHandled = false;
        setState(None);
    });
}

void SkipController::setItem(const QJsonObject& item) {
    m_item = item;
    // Manual config is per series + season; movies use their own id.
    const QString seriesId = item.value(QStringLiteral("SeriesId")).toString();
    const QString seasonId = item.value(QStringLiteral("SeasonId")).toString();
    if (!seriesId.isEmpty()) {
        m_configKey = QStringLiteral("series/%1/%2")
                          .arg(seriesId, seasonId.isEmpty()
                                             ? QStringLiteral("all")
                                             : seasonId);
    } else {
        const QString id = item.value(QStringLiteral("Id")).toString();
        m_configKey = id.isEmpty() ? QString() : QStringLiteral("item/%1").arg(id);
    }

    // Server markers (Emby 4.8+ chapter MarkerType).
    m_serverIntroStart = m_serverIntroEnd = m_serverOutroStart = -1.0;
    const IntroSkipRange intro = introSkipRangeFromItem(item);
    if (intro.isValid()) {
        m_serverIntroStart = intro.startSeconds;
        m_serverIntroEnd = intro.endSeconds;
    }
    for (const QJsonValue& v : item.value(QStringLiteral("Chapters")).toArray()) {
        const QJsonObject chapter = v.toObject();
        if (chapter.value(QStringLiteral("MarkerType")).toString().compare(
                QStringLiteral("CreditsStart"), Qt::CaseInsensitive) == 0) {
            m_serverOutroStart =
                chapter.value(QStringLiteral("StartPositionTicks")).toDouble() /
                10000000.0;
        }
    }

    loadManualConfig();
    m_introHandled = false;
    m_outroHandled = false;
    resolveRanges();
    setState(None);
}

void SkipController::resolveRanges() {
    if (m_manual.present && m_manual.skipIntro) {
        m_introStart = m_manual.introStart;
        m_introEnd = m_manual.introEnd;
    } else if (!m_manual.present) {
        m_introStart = m_serverIntroStart;
        m_introEnd = m_serverIntroEnd;
    } else {
        m_introStart = m_introEnd = -1.0;
    }
    if (m_manual.present && m_manual.skipOutro) {
        // Resolved against the live duration at evaluation time (see
        // outroStart()); store the negative offset here.
        m_outroStart = -static_cast<double>(m_manual.outroDuration) - 1.0;
    } else if (!m_manual.present) {
        m_outroStart = m_serverOutroStart;
    } else {
        m_outroStart = -1.0;
    }
    emit configChanged();
}

SkipController::Mode SkipController::effectiveMode() const {
    if (m_manual.present) {
        return m_manual.mode == ModeAutoSkip ? ModeAutoSkip : ModeShowButton;
    }
    return m_shellMode;
}

SkipController::State SkipController::evaluate(double position,
                                               double duration,
                                               double introStart,
                                               double introEnd,
                                               double outroStart, Mode mode,
                                               bool introHandled,
                                               bool outroHandled) {
    return static_cast<State>(evaluateSkipState(
        position, duration, introStart, introEnd, outroStart,
        static_cast<SkipMode>(mode), introHandled, outroHandled));
}

void SkipController::onPositionChanged() {
    if (m_player == nullptr) return;
    const double position = m_player->position();
    const double duration = m_player->duration();

    // Re-arm a segment once playback has moved back before it (user seeked).
    if (m_introHandled && m_introStart >= 0.0 &&
        position < m_introStart - 1.0) {
        m_introHandled = false;
    }
    double outro = m_outroStart;
    if (outro < -1.0 && duration > 0.0) outro = duration - (-outro - 1.0);
    if (m_outroHandled && outro >= 0.0 && position < outro - 1.0) {
        m_outroHandled = false;
    }

    const State next = evaluate(position, duration, m_introStart, m_introEnd,
                                m_outroStart, effectiveMode(), m_introHandled,
                                m_outroHandled);
    if (next != m_state) setState(next);
}

void SkipController::setState(State state) {
    if (m_state == state) return;
    m_state = state;
    if (state == IntroCountdown || state == OutroCountdown) {
        m_countdownMs = kCountdownMs;
        m_timer->start();
    } else {
        m_timer->stop();
        m_countdownMs = 0;
    }
    emit countdownChanged();
    emit stateChanged();
}

void SkipController::onTick() {
    m_countdownMs -= kTickMs;
    emit countdownChanged();
    if (m_countdownMs > 0) return;
    m_timer->stop();
    if (m_state == IntroCountdown) {
        skipIntro();
    } else if (m_state == OutroCountdown) {
        skipOutro();
    }
}

void SkipController::skipIntro() {
    m_introHandled = true;
    setState(None);
    if (m_player != nullptr && m_introEnd > 0.0) {
        m_player->seekAbsolute(m_introEnd);
    }
}

void SkipController::skipOutro() {
    m_outroHandled = true;
    setState(None);
    if (m_session == nullptr) return;
    if (m_session->playlist() != nullptr && m_session->playlist()->hasNext()) {
        m_session->playNext();
    } else if (m_player != nullptr && m_player->duration() > 0.0) {
        // Jump to the end; EOF handling then quits like a natural finish.
        m_player->seekAbsolute(m_player->duration());
    }
}

void SkipController::cancelSkip() {
    if (m_state == IntroButton || m_state == IntroCountdown) {
        m_introHandled = true;
    } else if (m_state == OutroButton || m_state == OutroCountdown) {
        m_outroHandled = true;
    }
    setState(None);
}

void SkipController::loadManualConfig() {
    m_manual = ManualConfig{};
    if (m_configKey.isEmpty() || m_configPath.isEmpty()) return;
    QSettings settings(m_configPath, QSettings::IniFormat);
    settings.beginGroup(m_configKey);
    if (settings.contains(QStringLiteral("skipIntro"))) {
        m_manual.present = true;
        m_manual.skipIntro = settings.value(QStringLiteral("skipIntro")).toBool();
        m_manual.introStart = settings.value(QStringLiteral("introStart"), 0).toInt();
        m_manual.introEnd = settings.value(QStringLiteral("introEnd"), 90).toInt();
        m_manual.skipOutro = settings.value(QStringLiteral("skipOutro")).toBool();
        m_manual.outroDuration =
            settings.value(QStringLiteral("outroDuration"), 90).toInt();
        m_manual.mode = settings.value(QStringLiteral("skipMode"), ModeShowButton)
                            .toInt();
    }
    settings.endGroup();
}

void SkipController::writeManualConfig() {
    if (m_configKey.isEmpty() || m_configPath.isEmpty()) return;
    QSettings settings(m_configPath, QSettings::IniFormat);
    settings.beginGroup(m_configKey);
    if (!m_manual.present) {
        settings.remove(QString());
    } else {
        settings.setValue(QStringLiteral("skipIntro"), m_manual.skipIntro);
        settings.setValue(QStringLiteral("introStart"), m_manual.introStart);
        settings.setValue(QStringLiteral("introEnd"), m_manual.introEnd);
        settings.setValue(QStringLiteral("skipOutro"), m_manual.skipOutro);
        settings.setValue(QStringLiteral("outroDuration"), m_manual.outroDuration);
        settings.setValue(QStringLiteral("skipMode"), m_manual.mode);
        settings.setValue(QStringLiteral("seriesName"),
                          m_item.value(QStringLiteral("SeriesName")).toString());
    }
    settings.endGroup();
    settings.sync();
}

void SkipController::saveManualConfig(bool skipIntro, int introStart,
                                      int introEnd, bool skipOutro,
                                      int outroDuration, int mode) {
    m_manual.present = true;
    m_manual.skipIntro = skipIntro;
    m_manual.introStart = qBound(0, introStart, 600);
    m_manual.introEnd = qBound(0, introEnd, 600);
    m_manual.skipOutro = skipOutro;
    m_manual.outroDuration = qBound(0, outroDuration, 600);
    m_manual.mode = mode == ModeAutoSkip ? ModeAutoSkip : ModeShowButton;
    writeManualConfig();
    m_introHandled = false;
    m_outroHandled = false;
    resolveRanges();
    onPositionChanged();
}

void SkipController::clearManualConfig() {
    m_manual = ManualConfig{};
    writeManualConfig();
    m_introHandled = false;
    m_outroHandled = false;
    resolveRanges();
    onPositionChanged();
}

} // namespace seal
