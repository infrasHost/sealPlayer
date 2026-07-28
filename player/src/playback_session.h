#pragma once

#include <QJsonObject>
#include <QObject>
#include <QString>

#include "emby_stream.h"
#include "playback_contract.h"
#include "startup_data.h"
// Full definition required: TrackController is exposed via Q_PROPERTY, so moc
// must see the complete type when registering the pointer meta-type.
#include "track_controller.h"

namespace seal {

class MpvPlayer;

/// Coordinates a single playback: it holds the decrypted startup data, the
/// resolved stream URL, and (once QML has instantiated the MpvPlayer FBO item)
/// wires up options, the reporter script, and the TrackController, then loads
/// the file.
///
/// main.cpp constructs this from the StartupData and exposes it to QML as the
/// `session` context property. Main.qml instantiates an MpvPlayer and calls
/// `session.attachPlayer(player)` from Component.onCompleted — the player must
/// live inside the QML scene graph to render, so it cannot be created in C++.
class PlaybackSession : public QObject {
    Q_OBJECT
    // Not a QML_ELEMENT: exposed to QML only as the `session` context property,
    // never instantiated in QML. (QML_UNCREATABLE here tripped MSVC C2737.)
    Q_PROPERTY(QString playMethod READ playMethod CONSTANT)
    Q_PROPERTY(QString mediaTitle READ mediaTitle CONSTANT)
    Q_PROPERTY(double startSeconds READ startSeconds CONSTANT)
    Q_PROPERTY(bool startFullscreen READ startFullscreen CONSTANT)
    Q_PROPERTY(int seekForwardSeconds READ seekForwardSeconds CONSTANT)
    Q_PROPERTY(int seekBackwardSeconds READ seekBackwardSeconds CONSTANT)
    Q_PROPERTY(double holdSpeed READ holdSpeed CONSTANT)
    Q_PROPERTY(int subtitleFontSize READ subtitleFontSize CONSTANT)
    Q_PROPERTY(seal::TrackController* tracks READ tracks NOTIFY tracksChanged)

public:
    /// [startup] is the validated payload; [reporterScriptPath] is the absolute
    /// path to reporter.lua next to the executable.
    PlaybackSession(StartupData startup, QString reporterScriptPath,
                    QObject* parent = nullptr);

    /// Whether URL resolution succeeded. If false, [errorMessage] explains why
    /// and the process should exit non-zero.
    bool isValid() const { return m_valid; }
    const QString& errorMessage() const { return m_error; }

    QString playMethod() const { return m_playMethod; }
    QString mediaTitle() const { return m_startup.title(); }
    double startSeconds() const { return m_startSeconds; }
    bool startFullscreen() const { return m_startFullscreen; }
    int seekForwardSeconds() const { return m_seekForwardSeconds; }
    int seekBackwardSeconds() const { return m_seekBackwardSeconds; }
    double holdSpeed() const { return m_holdSpeed; }
    int subtitleFontSize() const { return m_subtitleFontSize; }
    TrackController* tracks() const { return m_tracks; }

    /// Called from QML once the MpvPlayer item exists. Applies options, injects
    /// the reporter, builds the TrackController, loads the file, and arranges
    /// track defaults to apply on file-loaded.
    Q_INVOKABLE void attachPlayer(seal::MpvPlayer* player);

signals:
    void tracksChanged();

private:
    StartupData m_startup;
    QString m_reporterScriptPath;
    EmbyStream m_stream;
    QJsonObject m_source;
    QString m_sourceId;
    QString m_url;
    QString m_playMethod;
    double m_startSeconds = 0.0;
    bool m_startFullscreen = false;
    int m_seekForwardSeconds = 10;
    int m_seekBackwardSeconds = 10;
    double m_holdSpeed = 2.0;
    int m_subtitleFontSize = 40;
    bool m_autoSkipIntro = false;
    IntroSkipRange m_introRange;
    bool m_introSkipped = false;
    bool m_valid = false;
    QString m_error;

    MpvPlayer* m_player = nullptr;
    TrackController* m_tracks = nullptr;
};

} // namespace seal
