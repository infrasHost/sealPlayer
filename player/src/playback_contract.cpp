#include "playback_contract.h"

#include <QJsonDocument>
#include <QJsonValue>
#include <QRegularExpression>
#include <QSet>

namespace seal {

namespace {

void appendOption(QVector<MpvOption>& out, const QString& name,
                  const QVariant& value) {
    out.push_back(MpvOption{name, value});
}

const QSet<QString>& protectedOptions() {
    static const QSet<QString> options{
        // Render protocol and structured rendering controls.
        QStringLiteral("vo"),
        QStringLiteral("gpu-api"),
        QStringLiteral("gpu-context"),
        QStringLiteral("wid"),
        QStringLiteral("hwdec"),
        QStringLiteral("hwdec-codecs"),
        QStringLiteral("scale"),
        QStringLiteral("cscale"),
        QStringLiteral("dscale"),
        QStringLiteral("tscale"),
        QStringLiteral("deband"),
        QStringLiteral("video-sync"),
        QStringLiteral("interpolation"),
        QStringLiteral("vf"),
        QStringLiteral("video-filter"),
        QStringLiteral("glsl-shaders"),
        QStringLiteral("icc-profile"),
        QStringLiteral("target-colorspace-hint"),

        // Structured cache, audio, subtitle, language and network controls.
        QStringLiteral("cache"),
        QStringLiteral("cache-secs"),
        QStringLiteral("demuxer-max-bytes"),
        QStringLiteral("demuxer-max-back-bytes"),
        QStringLiteral("audio-channels"),
        QStringLiteral("stretch-image-subs-to-screen"),
        QStringLiteral("sub-font-size"),
        QStringLiteral("sub-border-size"),
        QStringLiteral("alang"),
        QStringLiteral("slang"),
        QStringLiteral("http-proxy"),
        QStringLiteral("tls-verify"),
        QStringLiteral("http-header-fields"),
        QStringLiteral("cookies"),
        QStringLiteral("cookies-file"),

        // Script/config injection and event-channel overrides.
        QStringLiteral("scripts"),
        QStringLiteral("script"),
        QStringLiteral("load-script"),
        QStringLiteral("load-scripts"),
        QStringLiteral("script-opts"),
        QStringLiteral("input-ipc-server"),
        QStringLiteral("input-conf"),
        QStringLiteral("input-commands"),
        QStringLiteral("config-dir"),
        QStringLiteral("include"),
        QStringLiteral("log-file"),
    };
    return options;
}

} // namespace

bool isProtectedMpvOption(const QString& optionName) {
    const QString key = optionName.trimmed().toLower();
    static const QRegularExpression validName(
        QStringLiteral("^[a-z0-9][a-z0-9-]*$"));
    return key.isEmpty() || !validName.match(key).hasMatch() ||
           protectedOptions().contains(key);
}

QVector<MpvOption> buildPlaybackMpvOptions(const QJsonObject& options) {
    QVector<MpvOption> out;

    // Immutable render protocol and safe defaults.
    appendOption(out, QStringLiteral("vo"), QStringLiteral("libmpv"));
    appendOption(out, QStringLiteral("gpu-api"), QStringLiteral("auto"));
    appendOption(out, QStringLiteral("hwdec"), QStringLiteral("auto-safe"));
    appendOption(out, QStringLiteral("cache"), QStringLiteral("yes"));
    appendOption(out, QStringLiteral("cache-secs"), 30);
    appendOption(out, QStringLiteral("demuxer-max-bytes"),
                 QStringLiteral("150MiB"));
    appendOption(out, QStringLiteral("demuxer-max-back-bytes"),
                 QStringLiteral("75MiB"));
    appendOption(out, QStringLiteral("sub-auto"), QStringLiteral("fuzzy"));
    appendOption(out, QStringLiteral("sub-ass-override"),
                 QStringLiteral("force"));
    appendOption(out, QStringLiteral("keep-open"), QStringLiteral("yes"));

    const QString hwdec =
        options.value(QStringLiteral("hardwareDecode")).toString();
    static const QSet<QString> allowedHwdec{
        QStringLiteral("auto-safe"), QStringLiteral("auto-copy-safe"),
        QStringLiteral("d3d11va-copy"), QStringLiteral("no")};
    if (allowedHwdec.contains(hwdec)) {
        appendOption(out, QStringLiteral("hwdec"), hwdec);
    }

    const QString renderer =
        options.value(QStringLiteral("rendererPreset")).toString();
    if (renderer == QLatin1String("quality")) {
        appendOption(out, QStringLiteral("scale"),
                     QStringLiteral("ewa_lanczossharp"));
        appendOption(out, QStringLiteral("cscale"),
                     QStringLiteral("ewa_lanczossharp"));
        appendOption(out, QStringLiteral("dscale"),
                     QStringLiteral("mitchell"));
        appendOption(out, QStringLiteral("deband"), QStringLiteral("yes"));
    } else if (renderer == QLatin1String("compatibility")) {
        appendOption(out, QStringLiteral("gpu-api"),
                     QStringLiteral("opengl"));
        appendOption(out, QStringLiteral("scale"),
                     QStringLiteral("bilinear"));
        appendOption(out, QStringLiteral("cscale"),
                     QStringLiteral("bilinear"));
        appendOption(out, QStringLiteral("deband"), QStringLiteral("no"));
    } else {
        appendOption(out, QStringLiteral("scale"),
                     QStringLiteral("spline36"));
        appendOption(out, QStringLiteral("cscale"),
                     QStringLiteral("spline36"));
        appendOption(out, QStringLiteral("dscale"),
                     QStringLiteral("mitchell"));
    }

    const int cacheSeconds =
        qBound(0, options.value(QStringLiteral("cacheSeconds")).toInt(30),
               3600);
    const int cacheMegabytes =
        qBound(0, options.value(QStringLiteral("cacheMegabytes")).toInt(150),
               4096);
    appendOption(out, QStringLiteral("cache"),
                 cacheMegabytes > 0 ? QStringLiteral("yes")
                                    : QStringLiteral("no"));
    appendOption(out, QStringLiteral("cache-secs"), cacheSeconds);
    appendOption(out, QStringLiteral("demuxer-max-bytes"),
                 QStringLiteral("%1MiB").arg(cacheMegabytes));
    appendOption(out, QStringLiteral("demuxer-max-back-bytes"),
                 QStringLiteral("%1MiB").arg(cacheMegabytes / 2));

    if (options.value(QStringLiteral("forceStereo")).toBool(false)) {
        appendOption(out, QStringLiteral("audio-channels"),
                     QStringLiteral("stereo"));
    }
    appendOption(
        out, QStringLiteral("stretch-image-subs-to-screen"),
        options.value(QStringLiteral("stretchImageSubtitles")).toBool(false)
            ? QStringLiteral("yes")
            : QStringLiteral("no"));
    appendOption(
        out, QStringLiteral("sub-font-size"),
        qBound(20,
               options.value(QStringLiteral("subtitleFontSize")).toInt(40),
               100));
    appendOption(
        out, QStringLiteral("sub-border-size"),
        qBound(0,
               options.value(QStringLiteral("subtitleBorderSize")).toInt(2),
               12));

    const QString audioLanguage =
        options.value(QStringLiteral("preferredAudioLanguage")).toString();
    const QString subtitleLanguage =
        options.value(QStringLiteral("preferredSubtitleLanguage")).toString();
    if (!audioLanguage.isEmpty()) {
        appendOption(out, QStringLiteral("alang"), audioLanguage);
    }
    if (!subtitleLanguage.isEmpty()) {
        appendOption(out, QStringLiteral("slang"), subtitleLanguage);
    }

    const QString proxy =
        options.value(QStringLiteral("httpProxy")).toString().trimmed();
    if (!proxy.isEmpty()) {
        appendOption(out, QStringLiteral("http-proxy"), proxy);
    }
    if (options.value(QStringLiteral("ignoreCertificateErrors"))
            .toBool(false)) {
        appendOption(out, QStringLiteral("tls-verify"), QStringLiteral("no"));
    }

    const QJsonObject custom =
        options.value(QStringLiteral("extraMpvOptions")).toObject();
    for (auto it = custom.constBegin(); it != custom.constEnd(); ++it) {
        const QString key = it.key().trimmed().toLower();
        if (isProtectedMpvOption(key) || it.value().isNull() ||
            it.value().isUndefined()) {
            continue;
        }
        appendOption(out, key, it.value().toVariant());
    }
    return out;
}

bool IntroSkipRange::isValid() const {
    return startSeconds >= 0.0 && endSeconds > startSeconds;
}

bool IntroSkipRange::contains(double positionSeconds) const {
    return isValid() && positionSeconds >= startSeconds &&
           positionSeconds < endSeconds;
}

IntroSkipRange introSkipRangeFromOptions(const QJsonObject& options) {
    return IntroSkipRange{
        options.value(QStringLiteral("introStartSeconds")).toDouble(-1.0),
        options.value(QStringLiteral("introEndSeconds")).toDouble(-1.0),
    };
}

bool shouldSkipIntro(const IntroSkipRange& range, double positionSeconds,
                     bool alreadySkipped) {
    return !alreadySkipped && range.contains(positionSeconds);
}

InitialTrackSelection initialTrackSelection(const QJsonObject& mediaSource,
                                            const QJsonObject& options) {
    const QJsonValue selectedAudio =
        options.value(QStringLiteral("initialAudioStreamIndex"));
    const QJsonValue selectedSubtitle =
        options.value(QStringLiteral("initialSubtitleStreamIndex"));
    return InitialTrackSelection{
        selectedAudio.isDouble()
            ? selectedAudio.toInt(-1)
            : mediaSource.value(QStringLiteral("DefaultAudioStreamIndex"))
                  .toInt(-1),
        selectedSubtitle.isDouble() ? selectedSubtitle.toInt(-1) : -1,
        options
            .value(QStringLiteral("initialSecondarySubtitleStreamIndex"))
            .toInt(-1),
    };
}

QByteArray trackEventLine(const QString& eventName, int embyIndex) {
    const QJsonObject event{{QStringLiteral("event"), eventName},
                            {QStringLiteral("emby_index"), embyIndex}};
    return QByteArrayLiteral("HILLS_MPV_EVENT:") +
           QJsonDocument(event).toJson(QJsonDocument::Compact) + '\n';
}

} // namespace seal
