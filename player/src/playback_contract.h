#pragma once

#include <QByteArray>
#include <QJsonObject>
#include <QString>
#include <QVariant>
#include <QVector>

namespace seal {

struct MpvOption {
    QString name;
    QVariant value;
};

/// Returns true when a custom option would override rendering, structured
/// network/authentication settings, script loading, or the player event
/// protocol. The Flutter shell applies the same policy; the native player
/// repeats it defensively because startup payloads are untrusted input.
bool isProtectedMpvOption(const QString& optionName);

/// Maps structured playbackOptions and safe custom entries to mpv options.
/// The immutable vo=libmpv option is always first and can never be replaced by
/// custom input.
QVector<MpvOption> buildPlaybackMpvOptions(const QJsonObject& options);

struct IntroSkipRange {
    double startSeconds = -1.0;
    double endSeconds = -1.0;

    bool isValid() const;
    bool contains(double positionSeconds) const;
};

IntroSkipRange introSkipRangeFromOptions(const QJsonObject& options);
bool shouldSkipIntro(const IntroSkipRange& range, double positionSeconds,
                     bool alreadySkipped);

struct InitialTrackSelection {
    int audioStreamIndex = -1;
    int subtitleStreamIndex = -1;
    int secondarySubtitleStreamIndex = -1;
};

InitialTrackSelection initialTrackSelection(const QJsonObject& mediaSource,
                                            const QJsonObject& options);

/// Encodes one runtime track-change event using the stdout line protocol.
QByteArray trackEventLine(const QString& eventName, int embyIndex);

} // namespace seal
