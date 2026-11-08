#include "render_contract.h"

#include <QJsonArray>
#include <QJsonValue>

namespace seal {

namespace {

/// The display the player aims at. `Adaptive` leaves the decision to mpv:
/// it converts HDR to the gamma curve of the (unknown) display, and keeps
/// HDR when the display reports itself as HDR capable.
enum class RenderTarget { Adaptive, Sdr, Hdr };

RenderTarget targetFor(const RenderPreferences& preferences,
                       VideoDisplayKind kind) {
    switch (preferences.priority) {
    case DisplayPriority::Auto:
        return RenderTarget::Adaptive;
    case DisplayPriority::Sdr:
        return RenderTarget::Sdr;
    case DisplayPriority::Hdr:
        return RenderTarget::Hdr;
    case DisplayPriority::DolbyVision:
        // Dolby Vision and plain HDR content keep their HDR signal; SDR
        // content is not pushed into a PQ curve.
        return (kind == VideoDisplayKind::Hdr ||
                kind == VideoDisplayKind::DolbyVision)
                   ? RenderTarget::Hdr
                   : RenderTarget::Sdr;
    }
    return RenderTarget::Adaptive;
}

QJsonObject firstVideoStream(const QJsonObject& mediaSource) {
    const QJsonArray streams =
        mediaSource.value(QStringLiteral("MediaStreams")).toArray();
    for (const QJsonValue& value : streams) {
        const QJsonObject stream = value.toObject();
        if (stream.value(QStringLiteral("Type")).toString().compare(
                QStringLiteral("Video"), Qt::CaseInsensitive) == 0) {
            return stream;
        }
    }
    return {};
}

} // namespace

RenderPreferences RenderPreferences::fromOptions(const QJsonObject& options) {
    RenderPreferences preferences;

    const QString priority =
        options.value(QStringLiteral("displayPriority")).toString().trimmed().toLower();
    if (priority == QLatin1String("dovi") ||
        priority == QLatin1String("dolbyvision")) {
        preferences.priority = DisplayPriority::DolbyVision;
    } else if (priority == QLatin1String("hdr")) {
        preferences.priority = DisplayPriority::Hdr;
    } else if (priority == QLatin1String("sdr")) {
        preferences.priority = DisplayPriority::Sdr;
    } else {
        preferences.priority = DisplayPriority::Auto;
    }

    const QString passthrough =
        options.value(QStringLiteral("hdrPassthrough")).toString().trimmed().toLower();
    if (passthrough == QLatin1String("on") || passthrough == QLatin1String("yes")) {
        preferences.passthrough = HdrPassthrough::On;
    } else if (passthrough == QLatin1String("off") ||
               passthrough == QLatin1String("no")) {
        preferences.passthrough = HdrPassthrough::Off;
    } else {
        preferences.passthrough = HdrPassthrough::Auto;
    }

    preferences.doviSoftwareDecode =
        options.value(QStringLiteral("doviSoftwareDecode")).toBool(true);
    return preferences;
}

VideoDisplayKind detectDisplayKind(const QJsonObject& mediaSource) {
    const QJsonObject stream = firstVideoStream(mediaSource);
    if (stream.isEmpty()) return VideoDisplayKind::Unknown;

    const QString range =
        stream.value(QStringLiteral("VideoRange")).toString().trimmed().toLower();
    const QString type =
        stream.value(QStringLiteral("VideoType")).toString().trimmed().toLower();
    const QString profile =
        stream.value(QStringLiteral("Profile")).toString().trimmed().toLower();
    const QString dvProfile =
        stream.value(QStringLiteral("DvProfile")).toString().trimmed().toLower();
    const QString extendedType =
        stream.value(QStringLiteral("ExtendedVideoType"))
            .toString().trimmed().toLower();
    const QString subType =
        stream.value(QStringLiteral("ExtendedVideoSubType"))
            .toString().trimmed().toLower();

    // Dolby Vision first: such a stream is HDR as well, but it needs the
    // DoVi treatment. Real Emby servers report VideoRange="DolbyVision" (not
    // the short "DV"), and classify the profile through ExtendedVideo*.
    if (range == QLatin1String("dv") ||
        range.contains(QStringLiteral("dolbyvision")) ||
        range.contains(QStringLiteral("dolby vision")) ||
        type == QLatin1String("dv") ||
        type.contains(QStringLiteral("dolbyvision")) ||
        profile.startsWith(QStringLiteral("dv")) ||
        dvProfile.startsWith(QStringLiteral("dv")) ||
        extendedType.contains(QStringLiteral("dolbyvision")) ||
        subType.startsWith(QStringLiteral("dovi"))) {
        return VideoDisplayKind::DolbyVision;
    }
    if (range.startsWith(QStringLiteral("hdr")) ||
        range == QLatin1String("hlg") || type.contains(QStringLiteral("hdr")) ||
        type == QLatin1String("hlg") ||
        extendedType.contains(QStringLiteral("hdr")) ||
        subType.contains(QStringLiteral("hdr"))) {
        return VideoDisplayKind::Hdr;
    }
    if (range == QLatin1String("sdr") || type == QLatin1String("sdr") ||
        extendedType == QLatin1String("sdr")) {
        return VideoDisplayKind::Sdr;
    }
    return VideoDisplayKind::Unknown;
}

bool isPureDolbyVision(const QJsonObject& mediaSource) {
    if (detectDisplayKind(mediaSource) != VideoDisplayKind::DolbyVision) {
        return false;
    }
    const QJsonObject stream = firstVideoStream(mediaSource);
    const QString subType =
        stream.value(QStringLiteral("ExtendedVideoSubType"))
            .toString().trimmed().toLower();
    const QString description =
        stream.value(QStringLiteral("ExtendedVideoSubTypeDescription"))
            .toString().trimmed().toLower();
    const QString dvProfile =
        stream.value(QStringLiteral("DvProfile")).toString().trimmed().toLower();
    const QString profile =
        stream.value(QStringLiteral("Profile")).toString().trimmed().toLower();

    // A "pure" Dolby Vision stream (Profile 5, e.g. dvhe.05) has no HDR10
    // base layer: hardware decoders drop the RPU and the picture comes out
    // with wrong colours. Only explicitly identified pure-DV sources are
    // decoded in software by default; when metadata is missing/ambiguous we
    // keep hardware decoding so playback stays usable, and the player's
    // HW/SW switch lets the user override either way.
    const bool noHdr10Base =
        subType.startsWith(QStringLiteral("doviprofile5")) ||
        subType.contains(QStringLiteral(".05.")) ||
        dvProfile.startsWith(QStringLiteral("dvhe.05")) ||
        dvProfile.startsWith(QStringLiteral("dvh1.05")) ||
        profile.startsWith(QStringLiteral("dvhe.05")) ||
        profile.startsWith(QStringLiteral("dvh1.05")) ||
        description.contains(QStringLiteral("profile 5")) ||
        description.contains(QStringLiteral("no hdr")) ||
        description.contains(QStringLiteral("without hdr"));
    if (!noHdr10Base) return false;

    // An explicit HDR10-compatible base layer wins over the profile hint.
    const bool hdr10Compatible =
        description.contains(QStringLiteral("hdr10")) &&
        (description.contains(QStringLiteral("compat")) ||
         description.contains(QStringLiteral("base")));
    return !hdr10Compatible;
}

QString displayKindLabel(VideoDisplayKind kind) {
    switch (kind) {
    case VideoDisplayKind::Sdr:
        return QStringLiteral("SDR");
    case VideoDisplayKind::Hdr:
        return QStringLiteral("HDR");
    case VideoDisplayKind::DolbyVision:
        return QStringLiteral("Dolby Vision");
    case VideoDisplayKind::Unknown:
        break;
    }
    return QStringLiteral("Unknown");
}

QVector<MpvOption> buildRenderMpvOptions(const RenderPreferences& preferences,
                                          VideoDisplayKind kind,
                                          const QJsonObject& mediaSource) {
    QVector<MpvOption> out;

    // Dolby Vision Profile 5 (no HDR10 base layer): Windows hardware decoders
    // drop the RPU metadata, which leaves the picture with the wrong colors.
    // Software decoding keeps it, so ffmpeg can apply the DoVi conversion.
    // DV with an HDR10-compatible base layer (Profile 7/8, the common WEB-DL
    // case) is safe to hardware-decode and stays on the user's hardwareDecode
    // setting; forcing 4K HEVC through software is a known source of
    // buffering timeouts (docs/troubleshooting.md).
    if (kind == VideoDisplayKind::DolbyVision &&
        preferences.doviSoftwareDecode && isPureDolbyVision(mediaSource)) {
        out.push_back(MpvOption{QStringLiteral("hwdec"), QStringLiteral("no")});
    }

    // HDR passthrough metadata. Only a D3D11 / winvk / Wayland context can
    // hand it to the display, but the option is harmless elsewhere.
    const QString hint =
        preferences.passthrough == HdrPassthrough::On
            ? QStringLiteral("yes")
            : preferences.passthrough == HdrPassthrough::Off
                  ? QStringLiteral("no")
                  : QStringLiteral("auto");
    out.push_back(
        MpvOption{QStringLiteral("target-colorspace-hint"), hint});

    // The display the player aims at.
    const RenderTarget target = targetFor(preferences, kind);
    if (target == RenderTarget::Sdr) {
        out.push_back(
            MpvOption{QStringLiteral("target-prim"), QStringLiteral("bt.709")});
        out.push_back(MpvOption{QStringLiteral("target-trc"),
                                QStringLiteral("gamma2.2")});
    } else if (target == RenderTarget::Hdr) {
        out.push_back(MpvOption{QStringLiteral("target-prim"),
                                QStringLiteral("bt.2020")});
        out.push_back(
            MpvOption{QStringLiteral("target-trc"), QStringLiteral("pq")});
    } else {
        out.push_back(
            MpvOption{QStringLiteral("target-prim"), QStringLiteral("auto")});
        out.push_back(
            MpvOption{QStringLiteral("target-trc"), QStringLiteral("auto")});
    }
    return out;
}

} // namespace seal
