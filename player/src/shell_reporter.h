#pragma once

#include <QByteArray>
#include <QElapsedTimer>
#include <QJsonObject>
#include <QObject>
#include <QString>

#include <functional>

#include "playback_contract.h"

namespace seal {

/// The single writer of the `HILLS_MPV_EVENT:` stdout protocol
/// (docs/protocol.md §3). Encoding lives in playback_contract (pure
/// functions); this class owns IO, time-pos throttling and the ordering rule
/// that a pending time-pos is flushed before any other event.
///
/// Thread affinity: every report*() call must come from the owner (GUI)
/// thread. After the Lua reporter is retired that is the only thread writing
/// to stdout, which removes the unguarded cross-thread FD race.
///
/// The Writer is injectable so contract tests can capture whole lines without
/// touching stdout. A QIODevice was deliberately not used: stdout is a FILE*,
/// Qt has no stdout QIODevice wrapper, and QIODevice::flush() is not a
/// virtual on QBuffer, so it could not assert the per-line flush the shell's
/// LineSplitter depends on.
class ShellReporter : public QObject {
    Q_OBJECT

public:
    using Writer = std::function<void(const QByteArray&)>;

    /// fwrite(line, 1, n, stdout) + fflush(stdout) — byte-identical to the
    /// retired inline writer in PlaybackSession.
    static Writer defaultStdoutWriter();

    explicit ShellReporter(QObject* parent = nullptr,
                           Writer writer = defaultStdoutWriter());
    ~ShellReporter() override;

    void setWriter(Writer writer);
    /// Default 100ms (~10Hz). Tests may lower it to avoid slow QTest::qWait.
    void setTimePosIntervalMs(int ms);
    int timePosIntervalMs() const { return m_intervalMs; }

    // Seven raw mpv lifecycle events (previously the retired Lua reporter).
    void reportStartFile(const StartFileEvent& event);
    void reportFileLoaded(const FileLoadedEvent& event);
    void reportSeek(const SeekEvent& event);
    void reportEndFile(const EndFileEvent& event);
    void reportTimePos(const TimePosEvent& event);
    void reportPause(const PauseEvent& event);
    void reportSpeed(const SpeedEvent& event);

    // Application-level events (previously written inline by PlaybackSession).
    void reportTrack(const QString& eventName, int embyIndex);
    void reportItemChanged(const ItemChange& change);
    void reportSettingsChanged(const QJsonObject& settings);
    void reportRouteChanged(const QString& routeId, const QString& url);
    void reportWindowChanged(int x, int y, int width, int height,
                             bool maximized);
    void reportPlaybackError(const PlaybackError& error);

private:
    /// Every non-time-pos event goes through here. Flushing the pending
    /// time-pos first is essential: otherwise `end-file` would reach the
    /// shell before a position sampled earlier, and PositionTicks /
    /// Stopped would be computed from a stale or reordered value.
    void emitLine(const QByteArray& line);
    void flushPendingTimePos();

    Writer m_writer;
    QElapsedTimer m_lastTimePos;
    TimePosEvent m_pending;
    bool m_hasPending = false;
    int m_intervalMs = 100;
};

} // namespace seal
