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

    /// Dolby Vision: hardware decoders drop the RPU metadata, so the picture
    /// comes out with the wrong colors. Decoding in software lets ffmpeg
    /// apply the DoVi metadata and fixes them (reference: "开启后配合软解可
    /// 修正杜比视界颜色").
    bool doviSoftwareDecode = true;

    static RenderPreferences fromOptions(const QJsonObject& options);
};

/// Detects the dynamic range from an Emby MediaSource (its video stream's
/// VideoRange / VideoType / Profile / DvProfile fields).
VideoDisplayKind detectDisplayKind(const QJsonObject& mediaSource);

/// "SDR" / "HDR" / "Dolby Vision" / "Unknown" — shown in the player UI.
QString displayKindLabel(VideoDisplayKind kind);

/// The mpv options that implement the rendering policy for [kind]:
///   - Dolby Vision + doviSoftwareDecode → hwdec=no (software decoding)
///   - target-colorspace-hint (HDR passthrough metadata)
///   - target-prim / target-trc (the display the player aims at)
QVector<MpvOption> buildRenderMpvOptions(const RenderPreferences& preferences,
                                          VideoDisplayKind kind);

} // namespace seal
