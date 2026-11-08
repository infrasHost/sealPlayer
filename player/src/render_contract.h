#pragma once

#include <QJsonObject>
#include <QString>
#include <QVector>

#include "playback_contract.h"

namespace seal {

/// Dynamic range of the video stream that is about to be played.
enum class VideoDisplayKind {
    Unknown = 0,
    Sdr,
    Hdr,
    DolbyVision,
};

/// Which display mode wins when the same content could be presented in
/// several ways. The reference player offers exactly these choices
/// ("杜比视界优先" / "HDR优先" / "SDR优先") and picks the profile of the
/// first matching entry.
enum class DisplayPriority {
    Auto = 0,
    DolbyVision,
    Hdr,
    Sdr,
};

/// mpv's --target-colorspace-hint (HDR passthrough metadata).
enum class HdrPassthrough {
    Auto = 0,
    On,
    Off,
};

/// Rendering policy coming from the shell (playbackOptions).
struct RenderPreferences {
    DisplayPriority priority = DisplayPriority::Auto;
    HdrPassthrough passthrough = HdrPassthrough::Auto;

    /// Dolby Vision Profile 5 (no HDR10 base layer): hardware decoders drop
    /// the RPU metadata, so the picture comes out with the wrong colors.
    /// When enabled, only such pure-DV sources are decoded in software;
    /// DV with an HDR10-compatible base layer stays on hardware decoding.
    /// The player's HW/SW switch overrides either decision at runtime.
    bool doviSoftwareDecode = true;

    static RenderPreferences fromOptions(const QJsonObject& options);
};

/// Detects the dynamic range from an Emby MediaSource's first video stream
/// (VideoRange / VideoType / Profile / DvProfile / ExtendedVideo*).
VideoDisplayKind detectDisplayKind(const QJsonObject& mediaSource);

/// True only for a Dolby Vision stream that is explicitly identified as
/// having **no** HDR10-compatible base layer (Profile 5 / dvhe.05 / a
/// description saying "no HDR10"). Missing or ambiguous metadata returns
/// false, i.e. hardware decoding stays the safe default.
bool isPureDolbyVision(const QJsonObject& mediaSource);

/// "SDR" / "HDR" / "Dolby Vision" / "Unknown" — shown in the player UI.
QString displayKindLabel(VideoDisplayKind kind);

/// The mpv options that implement the rendering policy for [kind]:
///   - pure Dolby Vision + doviSoftwareDecode → hwdec=no (software decoding)
///   - target-colorspace-hint (HDR passthrough metadata)
///   - target-prim / target-trc (the display the player aims at)
/// [mediaSource] carries the ExtendedVideo* metadata used by
/// isPureDolbyVision(); an empty object means "no evidence of pure DV".
QVector<MpvOption> buildRenderMpvOptions(
    const RenderPreferences& preferences, VideoDisplayKind kind,
    const QJsonObject& mediaSource = QJsonObject());

} // namespace seal
