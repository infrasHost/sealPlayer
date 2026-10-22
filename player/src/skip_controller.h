#pragma once

#include <QJsonObject>
#include <QObject>
#include <QString>

namespace seal {

class MpvPlayer;
class PlaybackSession;

/// Intro / outro skipping (mirrors the reference SkipIntroOutroManager).
///
/// Ranges come from two sources: Emby chapter markers on the item
/// (IntroStart / IntroEnd / CreditsStart) and a manual per-series/season
/// configuration the user edits in the player (persisted in an ini next to the
/// player's other config). Manual settings win when enabled.
///
/// Behaviour follows the shell's `introSkipMode` (off / showButton / autoSkip)
/// unless a manual config carries its own mode. `state` drives the overlay
/// button: a plain "skip" button, or a 5 s countdown button that auto-skips
/// unless clicked (cancel).
class SkipController : public QObject {
    Q_OBJECT
    Q_PROPERTY(int state READ state NOTIFY stateChanged)
    Q_PROPERTY(int countdownMs READ countdownMs NOTIFY countdownChanged)
    // Resolved ranges (seconds; -1 when absent) for the settings panel.
    Q_PROPERTY(double introStart READ introStart NOTIFY configChanged)
    Q_PROPERTY(double introEnd READ introEnd NOTIFY configChanged)
    Q_PROPERTY(double outroStart READ outroStart NOTIFY configChanged)
    // Manual per-series configuration.
    Q_PROPERTY(bool hasManualConfig READ hasManualConfig NOTIFY configChanged)
    Q_PROPERTY(bool manualSkipIntro READ manualSkipIntro NOTIFY configChanged)
    Q_PROPERTY(int manualIntroStart READ manualIntroStart NOTIFY configChanged)
    Q_PROPERTY(int manualIntroEnd READ manualIntroEnd NOTIFY configChanged)
    Q_PROPERTY(bool manualSkipOutro READ manualSkipOutro NOTIFY configChanged)
    Q_PROPERTY(int manualOutroDuration READ manualOutroDuration NOTIFY configChanged)
    Q_PROPERTY(int manualMode READ manualMode NOTIFY configChanged)
    Q_PROPERTY(bool canConfigure READ canConfigure NOTIFY configChanged)

public:
    enum State {
        None = 0,
        IntroButton,
        IntroCountdown,
        OutroButton,
        OutroCountdown,
    };
    Q_ENUM(State)

    enum Mode { ModeOff = 0, ModeShowButton = 1, ModeAutoSkip = 2 };
    Q_ENUM(Mode)

    static constexpr int kCountdownMs = 5000;

    SkipController(PlaybackSession* session, MpvPlayer* player,
                   const QString& configPath, Mode shellMode,
                   QObject* parent = nullptr);

    /// Re-evaluate ranges for a new item (chapters + manual config lookup).
    void setItem(const QJsonObject& item);

    int state() const { return m_state; }
    int countdownMs() const { return m_countdownMs; }
    double introStart() const { return m_introStart; }
    double introEnd() const { return m_introEnd; }
    double outroStart() const { return m_outroStart; }

    bool hasManualConfig() const { return m_manual.present; }
    bool manualSkipIntro() const { return m_manual.skipIntro; }
    int manualIntroStart() const { return m_manual.introStart; }
    int manualIntroEnd() const { return m_manual.introEnd; }
    bool manualSkipOutro() const { return m_manual.skipOutro; }
    int manualOutroDuration() const { return m_manual.outroDuration; }
    int manualMode() const { return m_manual.mode; }
    bool canConfigure() const { return !m_configKey.isEmpty(); }

    Q_INVOKABLE void skipIntro();
    Q_INVOKABLE void skipOutro();
    /// Dismiss the current button / countdown for this segment.
    Q_INVOKABLE void cancelSkip();

    /// Store manual settings for the current series/season and apply them.
    Q_INVOKABLE void saveManualConfig(bool skipIntro, int introStart,
                                      int introEnd, bool skipOutro,
                                      int outroDuration, int mode);
    Q_INVOKABLE void clearManualConfig();

    /// Pure helper: which state applies at [position] given the ranges and
    /// mode; exposed for tests.
    static State evaluate(double position, double duration, double introStart,
                          double introEnd, double outroStart, Mode mode,
                          bool introHandled, bool outroHandled);

signals:
    void stateChanged();
    void countdownChanged();
    void configChanged();

private:
    struct ManualConfig {
        bool present = false;
        bool skipIntro = false;
        int introStart = 0;
        int introEnd = 90;
        bool skipOutro = false;
        int outroDuration = 90;
        int mode = ModeShowButton;
    };

    void onPositionChanged();
    void onTick();
    void setState(State state);
    void resolveRanges();
    Mode effectiveMode() const;
    void loadManualConfig();
    void writeManualConfig();

    PlaybackSession* m_session;
    MpvPlayer* m_player;
    QString m_configPath;
    Mode m_shellMode;

    QJsonObject m_item;
    QString m_configKey;
    ManualConfig m_manual;

    double m_serverIntroStart = -1.0;
    double m_serverIntroEnd = -1.0;
    double m_serverOutroStart = -1.0;
    double m_introStart = -1.0;
    double m_introEnd = -1.0;
    double m_outroStart = -1.0;

    State m_state = None;
    int m_countdownMs = 0;
    bool m_introHandled = false;
    bool m_outroHandled = false;
    class QTimer* m_timer = nullptr;
};

} // namespace seal
