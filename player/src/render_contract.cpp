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
    const QJsonArray streams =
        mediaSource.value(QStringLiteral("MediaStreams")).toArray();
    for (const QJsonValue& value : streams) {
        const QJsonObject stream = value.toObject();
        if (stream.value(QStringLiteral("Type")).toString().compare(
                QStringLiteral("Video"), Qt::CaseInsensitive) != 0) {
            continue;
        }
        const QString range =
            stream.value(QStringLiteral("VideoRange")).toString().trimmed().toLower();
        const QString type =
            stream.value(QStringLiteral("VideoType")).toString().trimmed().toLower();
        const QString profile =
            stream.value(QStringLiteral("Profile")).toString().trimmed().toLower();
        const QString dvProfile =
            stream.value(QStringLiteral("DvProfile")).toString().trimmed().toLower();

        // Dolby Vision first: such a stream is HDR as well, but it needs the
        // DoVi treatment.
        if (range == QLatin1String("dv") || type == QLatin1String("dv") ||
            type.contains(QStringLiteral("dolbyvision")) ||
            profile.startsWith(QStringLiteral("dv")) ||
            dvProfile.startsWith(QStringLiteral("dv"))) {
            return VideoDisplayKind::DolbyVision;
        }
        if (range.startsWith(QStringLiteral("hdr")) ||
            range == QLatin1String("hlg") || type.contains(QStringLiteral("hdr")) ||
            type == QLatin1String("hlg")) {
            return VideoDisplayKind::Hdr;
        }
        if (range == QLatin1String("sdr") || type == QLatin1String("sdr")) {
            return VideoDisplayKind::Sdr;
        }
        // First video stream wins, even when the server tells us nothing
        // about its dynamic range.
        return VideoDisplayKind::Unknown;
    }
    return VideoDisplayKind::Unknown;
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
                                          VideoDisplayKind kind) {
    QVector<MpvOption> out;

    // Dolby Vision: the hardware decoders available on Windows drop the RPU
    // metadata, which leaves the picture with the wrong colors. Software
    // decoding keeps it, so ffmpeg can apply the DoVi conversion.
    if (kind == VideoDisplayKind::DolbyVision && preferences.doviSoftwareDecode) {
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
