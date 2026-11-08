#include "shell_reporter.h"

#include <QThread>

#include <algorithm>
#include <cstdio>

namespace seal {

ShellReporter::Writer ShellReporter::defaultStdoutWriter() {
    return [](const QByteArray& line) {
        std::fwrite(line.constData(), 1,
                    static_cast<std::size_t>(line.size()), stdout);
        std::fflush(stdout);
    };
}

ShellReporter::ShellReporter(QObject* parent, Writer writer)
    : QObject(parent), m_writer(std::move(writer)) {}

ShellReporter::~ShellReporter() {
    // A process that exits inside a throttle window would otherwise drop the
    // last position update.
    flushPendingTimePos();
}

void ShellReporter::setWriter(Writer writer) { m_writer = std::move(writer); }

void ShellReporter::setTimePosIntervalMs(int ms) {
    m_intervalMs = std::max(0, ms);
}

void ShellReporter::emitLine(const QByteArray& line) {
    Q_ASSERT(QThread::currentThread() == thread());
    flushPendingTimePos();
    m_writer(line);
}

void ShellReporter::flushPendingTimePos() {
    if (!m_hasPending) return;
    const TimePosEvent pending = m_pending;
    m_hasPending = false;
    m_lastTimePos.restart();
    m_writer(timePosEventLine(pending));
}

void ShellReporter::reportTimePos(const TimePosEvent& event) {
    Q_ASSERT(QThread::currentThread() == thread());
    if (!m_lastTimePos.isValid() || m_lastTimePos.elapsed() >= m_intervalMs) {
        // The window closed. `event` is newer than anything pending, so write
        // it directly and discard the stale pending value. No QTimer: the
        // next time-pos (one frame later), any other event, or destruction
        // all flush pending values, and the class stays usable from a
        // QCoreApplication without an event dispatcher.
        m_hasPending = false;
        m_lastTimePos.restart();
        m_writer(timePosEventLine(event));
        return;
    }
    // Keep the newest value, not the first: the shell wants the freshest
    // position when the window closes.
    m_pending = event;
    m_hasPending = true;
}

void ShellReporter::reportStartFile(const StartFileEvent& event) {
    emitLine(startFileEventLine(event));
}

void ShellReporter::reportFileLoaded(const FileLoadedEvent& event) {
    emitLine(fileLoadedEventLine(event));
}

void ShellReporter::reportSeek(const SeekEvent& event) {
    emitLine(seekEventLine(event));
}

void ShellReporter::reportEndFile(const EndFileEvent& event) {
    emitLine(endFileEventLine(event));
}

void ShellReporter::reportPause(const PauseEvent& event) {
    emitLine(pauseEventLine(event));
}

void ShellReporter::reportSpeed(const SpeedEvent& event) {
    emitLine(speedEventLine(event));
}

void ShellReporter::reportTrack(const QString& eventName, int embyIndex) {
    emitLine(trackEventLine(eventName, embyIndex));
}

void ShellReporter::reportItemChanged(const ItemChange& change) {
    emitLine(itemChangedEventLine(change));
}

void ShellReporter::reportSettingsChanged(const QJsonObject& settings) {
    emitLine(settingsChangedEventLine(settings));
}

void ShellReporter::reportRouteChanged(const QString& routeId,
                                       const QString& url) {
    emitLine(routeChangedEventLine(routeId, url));
}

void ShellReporter::reportWindowChanged(int x, int y, int width, int height,
                                        bool maximized) {
    emitLine(windowChangedEventLine(x, y, width, height, maximized));
}

void ShellReporter::reportPlaybackError(const PlaybackError& error) {
    emitLine(playbackErrorEventLine(error));
}

} // namespace seal
