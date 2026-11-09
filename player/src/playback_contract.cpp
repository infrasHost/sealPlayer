#include "playback_contract.h"

#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonValue>
#include <QRegularExpression>
#include <QSet>
#include <QStringList>
#include <QUrl>
#include <QUrlQuery>

#include "render_contract.h"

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
        QStringLiteral("stream-buffer-size"),
        QStringLiteral("demuxer-max-bytes"),
        QStringLiteral("demuxer-max-back-bytes"),
        QStringLiteral("cache-on-disk"),
        QStringLiteral("demuxer-cache-dir"),
        QStringLiteral("demuxer-cache-unlink-files"),
        QStringLiteral("audio-channels"),
        QStringLiteral("volume"),
        QStringLiteral("stretch-image-subs-to-screen"),
        QStringLiteral("sub-font-size"),
        QStringLiteral("sub-border-size"),
        QStringLiteral("sub-font"),
        QStringLiteral("sub-pos"),
        QStringLiteral("sub-shadow-offset"),
        QStringLiteral("sub-scale"),
        QStringLiteral("sub-bold"),
        QStringLiteral("sub-ass-override"),
        QStringLiteral("sub-color"),
        QStringLiteral("sub-border-color"),
        QStringLiteral("sub-shadow-color"),
        QStringLiteral("secondary-sub-pos"),
        QStringLiteral("secondary-sub-ass-override"),
        QStringLiteral("alang"),
        QStringLiteral("slang"),
        QStringLiteral("http-proxy"),
        QStringLiteral("tls-verify"),
        QStringLiteral("network-timeout"),
        QStringLiteral("stream-lavf-o"),
        QStringLiteral("demuxer-lavf-o"),
        QStringLiteral("user-agent"),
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
        QStringLiteral("msg-level"),

        // Structured options buildPlaybackMpvOptions() emits itself (and the
        // player-controlled properties set elsewhere). Custom entries are
        // appended last, so without these in the whitelist they would
        // silently override the structured value. Keep the set aligned with
        // the Flutter shell's _reservedMpvOptions.
        QStringLiteral("keep-open"),
        QStringLiteral("sub-auto"),
        QStringLiteral("sub-fonts-dir"),
        QStringLiteral("sub-delay"),
        QStringLiteral("target-prim"),
        QStringLiteral("target-trc"),
        QStringLiteral("volume-max"),
        QStringLiteral("secondary-sub-delay"),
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

QString stallTimeoutMessage(double positionSeconds, int seconds,
                            const QString& displayKind) {
    const int total = qMax(0, static_cast<int>(positionSeconds));
    const QString at =
        total >= 3600
            ? QStringLiteral("%1:%2:%3")
                  .arg(total / 3600)
                  .arg(total / 60 % 60, 2, 10, QLatin1Char('0'))
                  .arg(total % 60, 2, 10, QLatin1Char('0'))
            : QStringLiteral("%1:%2")
                  .arg(total / 60, 2, 10, QLatin1Char('0'))
                  .arg(total % 60, 2, 10, QLatin1Char('0'));
    return QStringLiteral(
               "播放中缓冲超时：在 %1 处等待数据超过 %2 秒（%3）；"
               "详情见诊断日志。")
        .arg(at)
        .arg(seconds)
        .arg(displayKind);
}

bool usesNativeVideoOutput(const QJsonObject& options) {
    return options.value(QStringLiteral("rendererPreset")).toString() !=
           QLatin1String("compatibility");
}

RenderPreferences renderPreferencesFor(const QJsonObject& options) {
    RenderPreferences preferences = RenderPreferences::fromOptions(options);
    // gpu-next applies the Dolby Vision RPU itself, with hardware decoding
    // too (verified on a Profile 5 sample): the software-decode workaround
    // is only needed by the legacy render API.
    if (usesNativeVideoOutput(options)) preferences.doviSoftwareDecode = false;
    return preferences;
}

int splitAudioConnectionTrackCount(const QJsonObject& mediaSource) {
    static const QSet<QString> mp4Family{
        QStringLiteral("mp4"), QStringLiteral("m4v"), QStringLiteral("mov")};
    bool isMp4 = false;
    for (const QString& part :
         mediaSource.value(QStringLiteral("Container")).toString()
             .toLower().split(QLatin1Char(','), Qt::SkipEmptyParts)) {
        if (mp4Family.contains(part.trimmed())) isMp4 = true;
    }
    if (!isMp4) return 0;
    int embeddedAudio = 0;
    for (const QJsonValue& v :
         mediaSource.value(QStringLiteral("MediaStreams")).toArray()) {
        const QJsonObject s = v.toObject();
        if (s.value(QStringLiteral("Type")).toString() !=
            QLatin1String("Audio")) {
            continue;
        }
        // An audio stream that is not inside this file would break the
        // "same file, same order" mapping of the second connection.
        if (s.value(QStringLiteral("IsExternal")).toBool(false)) return 0;
        ++embeddedAudio;
    }
    return embeddedAudio;
}

QVector<MpvOption> buildPlaybackMpvOptions(const QJsonObject& options,
                                           const QJsonObject& mediaSource) {
    QVector<MpvOption> out;

    // Diagnostics first so every later option lands in the log. The terminal
    // level stays quiet unless the shell asked for a debug log, in which case
    // everything also goes to a per-launch file.
    const bool mpvLog =
        options.value(QStringLiteral("mpvLogEnabled")).toBool(false);
    appendOption(out, QStringLiteral("msg-level"),
                 mpvLog ? QStringLiteral("all=debug")
                        : QStringLiteral("all=warn"));
    const QString logFile = mpvLog
        ? mpvLogFilePath(options.value(QStringLiteral("logDir")).toString(),
                         QDateTime::currentDateTime())
        : QString();
    if (!logFile.isEmpty()) {
        appendOption(out, QStringLiteral("log-file"), logFile);
    }

    // Immutable render protocol and safe defaults.
    // Video output (fixed for the process, see usesNativeVideoOutput()).
    const bool nativeVideo = usesNativeVideoOutput(options);
    if (nativeVideo) {
        appendOption(out, QStringLiteral("vo"), QStringLiteral("gpu-next"));
        appendOption(out, QStringLiteral("gpu-context"),
                     QStringLiteral("d3d11"));
        appendOption(out, QStringLiteral("gpu-api"), QStringLiteral("d3d11"));
    } else {
        appendOption(out, QStringLiteral("vo"), QStringLiteral("libmpv"));
        appendOption(out, QStringLiteral("gpu-api"), QStringLiteral("auto"));
    }
    appendOption(out, QStringLiteral("hwdec"), QStringLiteral("auto-safe"));
    appendOption(out, QStringLiteral("cache"), QStringLiteral("yes"));
    appendOption(out, QStringLiteral("cache-secs"), 30);
    appendOption(out, QStringLiteral("demuxer-max-bytes"),
                 QStringLiteral("150MiB"));
    appendOption(out, QStringLiteral("demuxer-max-back-bytes"),
                 QStringLiteral("75MiB"));
    appendOption(out, QStringLiteral("sub-auto"), QStringLiteral("fuzzy"));
    appendOption(out, QStringLiteral("keep-open"), QStringLiteral("yes"));

    // Network resilience, mirroring the reference player's pre-initialize
    // options (FUN_1401a86b0.c:87-98). reconnect* are FFmpeg *stream*
    // (AVIO/protocol) options, not demuxer options: the reference used
    // demuxer-lavf-o and mpv logged "Could not set AVOption reconnect='1'",
    // so those values never took effect. stream-lavf-o is the correct layer
    // (verified against the bundled libmpv: no AVOption error on open).
    appendOption(out, QStringLiteral("network-timeout"), QStringLiteral("30"));
    appendOption(out, QStringLiteral("stream-lavf-o"),
                 QStringLiteral("reconnect=1,reconnect_streamed=1,"
                                "reconnect_on_network_error=1,"
                                "reconnect_delay_max=31"));
    appendOption(out, QStringLiteral("user-agent"),
                 QStringLiteral("sealPlayer/Windows"));

    // Some mp4 files interleave their video and audio samples many MiB apart
    // (12 MiB on one 4K sample, ~34 MiB further into another). Read through a
    // single connection in timeline order, every hop across that gap becomes
    // a new HTTP Range request and playback sits in paused-for-cache. The
    // real fix is reading the audio through a second connection
    // (splitAudioConnectionTrackCount()); this buffer is only the
    // fallback for sources that do not qualify, and stays small enough that
    // a seek does not first read through hundreds of MiB.
    // See docs/troubleshooting.md.
    appendOption(out, QStringLiteral("stream-buffer-size"),
                 QStringLiteral("16MiB"));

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

    // Rendering policy (HDR / Dolby Vision). It comes after the generic
    // presets because a *pure* Dolby Vision stream (no HDR10 base layer)
    // overrides the hardware decoder: software decoding keeps the RPU
    // metadata and fixes the colors. DV with an HDR10-compatible base layer
    // keeps the user's hardwareDecode setting.
    for (const MpvOption& option :
         buildRenderMpvOptions(renderPreferencesFor(options),
                               detectDisplayKind(mediaSource), mediaSource)) {
        appendOption(out, option.name, option.value);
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

    // On-disk cache (reference: 已缓存的视频将存入磁盘). mpv writes the
    // demuxer cache into `demuxer-cache-dir`; the cache file stays open
    // while playing, so it is removed when the cache is destroyed
    // ("whendone") — "immediate" cannot unlink an open file on Windows.
    const bool diskCache =
        options.value(QStringLiteral("diskCacheEnabled")).toBool(false);
    const int diskCacheMegabytes =
        qBound(0, options.value(QStringLiteral("diskCacheMegabytes")).toInt(512),
               65536);
    appendOption(out, QStringLiteral("cache-on-disk"),
                 diskCache ? QStringLiteral("yes") : QStringLiteral("no"));
    if (diskCache) {
        const QString cacheDir =
            options.value(QStringLiteral("diskCacheDirectory")).toString().trimmed();
        if (!cacheDir.isEmpty()) {
            appendOption(out, QStringLiteral("demuxer-cache-dir"), cacheDir);
        }
        appendOption(out, QStringLiteral("demuxer-cache-unlink-files"),
                     QStringLiteral("whendone"));
        // The disk cache replaces the in-memory one, so it is the size that
        // counts.
        appendOption(out, QStringLiteral("demuxer-max-bytes"),
                     QStringLiteral("%1MiB").arg(diskCacheMegabytes));
        appendOption(out, QStringLiteral("demuxer-max-back-bytes"),
                     QStringLiteral("%1MiB").arg(diskCacheMegabytes / 2));
    }

    if (options.value(QStringLiteral("forceStereo")).toBool(false)) {
        appendOption(out, QStringLiteral("audio-channels"),
                     QStringLiteral("stereo"));
    }
    appendOption(
        out, QStringLiteral("stretch-image-subs-to-screen"),
        options.value(QStringLiteral("stretchImageSubtitles")).toBool(false)
            ? QStringLiteral("yes")
            : QStringLiteral("no"));
    for (const MpvOption& option :
         SubtitleStyle::fromOptions(options).toMpvOptions()) {
        appendOption(out, option.name, option.value);
    }
    // Fonts the user imported in the shell; libass scans this directory in
    // addition to system fonts, so `sub-font` can name one of them.
    const QString fontsDir =
        options.value(QStringLiteral("subFontsDir")).toString().trimmed();
    if (!fontsDir.isEmpty()) {
        appendOption(out, QStringLiteral("sub-fonts-dir"), fontsDir);
    }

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

QString mpvConfigIncludePath(const QJsonObject& options) {
    const QString path = options.value(QStringLiteral("mpvConfig")).toString();
    if (path.isEmpty()) return QString();
    if (!QFileInfo::exists(path)) return QString();
    return path;
}

QString mpvLogFilePath(const QString& logDir, const QDateTime& now) {
    const QString dir = logDir.trimmed();
    if (dir.isEmpty()) return QString();
    return QDir(dir).filePath(
        now.toString(QStringLiteral("yy-MM-dd_HH-mm-ss")) +
        QStringLiteral(".log"));
}

QString normalizeAssOverride(const QString& value) {
    static const QSet<QString> allowed{
        QStringLiteral("no"), QStringLiteral("yes"), QStringLiteral("scale"),
        QStringLiteral("force"), QStringLiteral("strip")};
    const QString lower = value.trimmed().toLower();
    return allowed.contains(lower) ? lower : QString();
}

namespace {

bool isColor(const QString& value) {
    static const QRegularExpression pattern(
        QStringLiteral("^#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$"));
    return pattern.match(value).hasMatch();
}

// mpv wants #RRGGBB / #RRGGBBAA; the shell stores Flutter-style #AARRGGBB.
QString toMpvColor(const QString& argb) {
    if (argb.size() == 9) {
        return QLatin1Char('#') + argb.mid(3, 6) + argb.mid(1, 2);
    }
    return argb;
}

} // namespace

SubtitleStyle SubtitleStyle::fromOptions(const QJsonObject& options) {
    SubtitleStyle style;
    style.fontSize =
        qBound(20, options.value(QStringLiteral("subtitleFontSize")).toInt(40),
               100);
    style.borderSize =
        qBound(0, options.value(QStringLiteral("subtitleBorderSize")).toInt(2),
               12);
    style.font = options.value(QStringLiteral("subtitleFont")).toString();
    style.position = qBound(
        0, options.value(QStringLiteral("subtitlePosition")).toInt(100), 150);
    style.shadowOffset = qBound(
        0, options.value(QStringLiteral("subtitleShadowOffset")).toInt(0), 20);
    style.scale = qBound(
        0.1, options.value(QStringLiteral("subtitleScale")).toDouble(1.0), 3.0);
    style.bold = options.value(QStringLiteral("subtitleBold")).toBool(false);
    const QString ass = normalizeAssOverride(
        options.value(QStringLiteral("subtitleAssOverride")).toString());
    if (!ass.isEmpty()) style.assOverride = ass;
    const QString color =
        options.value(QStringLiteral("subtitleColor")).toString();
    if (isColor(color)) style.color = color;
    const QString border =
        options.value(QStringLiteral("subtitleBorderColor")).toString();
    if (isColor(border)) style.borderColor = border;
    const QString shadow =
        options.value(QStringLiteral("subtitleShadowColor")).toString();
    if (isColor(shadow)) style.shadowColor = shadow;
    style.secondaryPosition = qBound(
        0, options.value(QStringLiteral("secondarySubtitlePosition")).toInt(0),
        150);
    const QString secondaryAss = normalizeAssOverride(
        options.value(QStringLiteral("secondarySubtitleAssOverride"))
            .toString());
    if (!secondaryAss.isEmpty()) style.secondaryAssOverride = secondaryAss;
    return style;
}

QJsonObject SubtitleStyle::toOptions() const {
    return QJsonObject{
        {QStringLiteral("subtitleFontSize"), fontSize},
        {QStringLiteral("subtitleBorderSize"), borderSize},
        {QStringLiteral("subtitleFont"), font},
        {QStringLiteral("subtitlePosition"), position},
        {QStringLiteral("subtitleShadowOffset"), shadowOffset},
        {QStringLiteral("subtitleScale"), scale},
        {QStringLiteral("subtitleBold"), bold},
        {QStringLiteral("subtitleAssOverride"), assOverride},
        {QStringLiteral("subtitleColor"), color},
        {QStringLiteral("subtitleBorderColor"), borderColor},
        {QStringLiteral("subtitleShadowColor"), shadowColor},
        {QStringLiteral("secondarySubtitlePosition"), secondaryPosition},
        {QStringLiteral("secondarySubtitleAssOverride"), secondaryAssOverride},
    };
}

QVector<MpvOption> SubtitleStyle::toMpvOptions() const {
    QVector<MpvOption> out;
    appendOption(out, QStringLiteral("sub-font-size"), fontSize);
    appendOption(out, QStringLiteral("sub-border-size"), borderSize);
    if (!font.isEmpty()) appendOption(out, QStringLiteral("sub-font"), font);
    appendOption(out, QStringLiteral("sub-pos"), position);
    appendOption(out, QStringLiteral("sub-shadow-offset"), shadowOffset);
    appendOption(out, QStringLiteral("sub-scale"), scale);
    appendOption(out, QStringLiteral("sub-bold"),
                 bold ? QStringLiteral("yes") : QStringLiteral("no"));
    appendOption(out, QStringLiteral("sub-ass-override"), assOverride);
    appendOption(out, QStringLiteral("sub-color"), toMpvColor(color));
    appendOption(out, QStringLiteral("sub-border-color"),
                 toMpvColor(borderColor));
    appendOption(out, QStringLiteral("sub-shadow-color"),
                 toMpvColor(shadowColor));
    appendOption(out, QStringLiteral("secondary-sub-pos"), secondaryPosition);
    appendOption(out, QStringLiteral("secondary-sub-ass-override"),
                 secondaryAssOverride);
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

IntroSkipRange introSkipRangeFromItem(const QJsonObject& item) {
    IntroSkipRange range;
    for (const QJsonValue& v : item.value(QStringLiteral("Chapters")).toArray()) {
        const QJsonObject chapter = v.toObject();
        const QString marker =
            chapter.value(QStringLiteral("MarkerType")).toString().toLower();
        const double seconds =
            chapter.value(QStringLiteral("StartPositionTicks")).toDouble(-1.0) /
            10000000.0;
        if (seconds < 0.0) continue;
        if (marker == QLatin1String("introstart")) {
            range.startSeconds = seconds;
        } else if (marker == QLatin1String("introend")) {
            range.endSeconds = seconds;
        }
    }
    return range;
}

SkipState evaluateSkipState(double position, double duration,
                            double introStart, double introEnd,
                            double outroStart, SkipMode mode,
                            bool introHandled, bool outroHandled) {
    // Positions within a quarter second before a range start count as inside
    // so a seek landing exactly on the boundary still triggers.
    constexpr double kEpsilon = 0.25;
    if (mode == SkipMode::Off) return SkipState::None;
    const bool countdown = mode == SkipMode::AutoSkip;
    if (!introHandled && introStart >= 0.0 && introEnd > introStart &&
        position >= introStart - kEpsilon && position < introEnd) {
        return countdown ? SkipState::IntroCountdown : SkipState::IntroButton;
    }
    double outro = outroStart;
    if (outro < -1.0 && duration > 0.0) outro = duration - (-outro - 1.0);
    if (!outroHandled && outro >= 0.0 && duration > 0.0 &&
        position >= outro - kEpsilon && position < duration) {
        return countdown ? SkipState::OutroCountdown : SkipState::OutroButton;
    }
    return SkipState::None;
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

QByteArray wrapEvent(const QJsonObject& event) {
    return QByteArrayLiteral("HILLS_MPV_EVENT:") +
           QJsonDocument(event).toJson(QJsonDocument::Compact) + '\n';
}

QString endFileReasonString(int mpvReasonCode) {
    // mpv_end_file_reason (mpv/client.h): EOF=0, STOP=2, QUIT=3, ERROR=4,
    // REDIRECT=5. The shell parses `reason` with _asString and treats
    // `error` as a failed stop, so this must stay a string.
    switch (mpvReasonCode) {
    case 0: return QStringLiteral("eof");
    case 2: return QStringLiteral("stop");
    case 3: return QStringLiteral("quit");
    case 4: return QStringLiteral("error");
    case 5: return QStringLiteral("redirect");
    default: return QStringLiteral("unknown");
    }
}

QByteArray trackEventLine(const QString& eventName, int embyIndex) {
    const QJsonObject event{{QStringLiteral("event"), eventName},
                            {QStringLiteral("emby_index"), embyIndex}};
    return wrapEvent(event);
}

QByteArray itemChangedEventLine(const ItemChange& change) {
    const QJsonObject event{
        {QStringLiteral("event"), QStringLiteral("item-changed")},
        {QStringLiteral("item_id"), change.itemId},
        {QStringLiteral("media_source_id"), change.mediaSourceId},
        {QStringLiteral("play_session_id"), change.playSessionId},
        {QStringLiteral("play_method"), change.playMethod},
        {QStringLiteral("run_time_ticks"),
         static_cast<double>(change.runTimeTicks)},
        {QStringLiteral("audio_index"), change.audioStreamIndex},
        {QStringLiteral("subtitle_index"), change.subtitleStreamIndex},
    };
    return wrapEvent(event);
}

QByteArray settingsChangedEventLine(const QJsonObject& settings) {
    const QJsonObject event{
        {QStringLiteral("event"), QStringLiteral("settings-changed")},
        {QStringLiteral("settings"), settings},
    };
    return wrapEvent(event);
}

QByteArray routeChangedEventLine(const QString& routeId, const QString& url) {
    const QJsonObject event{
        {QStringLiteral("event"), QStringLiteral("route-changed")},
        {QStringLiteral("route_id"), routeId},
        {QStringLiteral("url"), url},
    };
    return wrapEvent(event);
}

QByteArray startFileEventLine(const StartFileEvent& data) {
    QJsonObject event;
    event.insert(QStringLiteral("event"), QStringLiteral("start-file"));
    // No `reason` key: mpv_event_start_file only carries playlist_entry_id,
    // and the Lua start-file handler never emitted one.
    if (data.hasEntryId) {
        event.insert(QStringLiteral("playlist_entry_id"), data.entryId);
    }
    event.insert(QStringLiteral("playlist_pos"), data.playlistPos);
    return wrapEvent(event);
}

QByteArray fileLoadedEventLine(const FileLoadedEvent& data) {
    const QJsonObject event{
        {QStringLiteral("event"), QStringLiteral("file-loaded")},
        {QStringLiteral("playlist_pos"), data.playlistPos},
        {QStringLiteral("time_pos"), data.timePos},
        {QStringLiteral("media_title"), data.mediaTitle},
        {QStringLiteral("path"), data.path},
    };
    return wrapEvent(event);
}

QByteArray seekEventLine(const SeekEvent& data) {
    const QJsonObject event{
        {QStringLiteral("event"), QStringLiteral("seek")},
        {QStringLiteral("playlist_pos"), data.playlistPos},
        {QStringLiteral("time_pos"), data.timePos},
    };
    return wrapEvent(event);
}

QByteArray endFileEventLine(const EndFileEvent& data) {
    QJsonObject event;
    event.insert(QStringLiteral("event"), QStringLiteral("end-file"));
    if (data.hasEntryId) {
        event.insert(QStringLiteral("playlist_entry_id"), data.entryId);
    }
    event.insert(QStringLiteral("playlist_pos"), data.playlistPos);
    event.insert(QStringLiteral("reason"),
                 endFileReasonString(data.reasonCode));
    // Lua's `error = event.error` is a human-readable string that is simply
    // absent when nil. Keep both the type and the omission rule.
    if (!data.errorString.isEmpty()) {
        event.insert(QStringLiteral("error"), data.errorString);
    }
    event.insert(QStringLiteral("time_pos"), data.timePos);
    return wrapEvent(event);
}

QByteArray timePosEventLine(const TimePosEvent& data) {
    const QJsonObject event{
        {QStringLiteral("event"), QStringLiteral("time-pos")},
        {QStringLiteral("playlist_pos"), data.playlistPos},
        {QStringLiteral("time_pos"), data.timePos},
    };
    return wrapEvent(event);
}

QByteArray pauseEventLine(const PauseEvent& data) {
    const QJsonObject event{
        {QStringLiteral("event"), QStringLiteral("pause")},
        {QStringLiteral("playlist_pos"), data.playlistPos},
        {QStringLiteral("paused"), data.paused},
    };
    return wrapEvent(event);
}

QByteArray speedEventLine(const SpeedEvent& data) {
    const QJsonObject event{
        {QStringLiteral("event"), QStringLiteral("speed")},
        {QStringLiteral("playlist_pos"), data.playlistPos},
        {QStringLiteral("speed"), data.speed},
    };
    return wrapEvent(event);
}

QByteArray windowChangedEventLine(int x, int y, int width, int height,
                                  bool maximized) {
    const QJsonObject event{
        {QStringLiteral("event"), QStringLiteral("window-changed")},
        {QStringLiteral("x"), x},
        {QStringLiteral("y"), y},
        {QStringLiteral("width"), width},
        {QStringLiteral("height"), height},
        {QStringLiteral("maximized"), maximized},
    };
    return wrapEvent(event);
}

int playlistPosForEvent(const PlaylistPositions& p) {
    if (p.hasPlaylistPos && p.playlistPos >= 0) {
        return static_cast<int>(p.playlistPos);
    }
    if (p.hasPlayingPos) return static_cast<int>(p.playingPos);
    return -1;
}

int playlistPosForBoundary(const PlaylistPositions& p) {
    // mp.get_property_number only substitutes its default when the property
    // is *unavailable*, not when the value happens to be -1. Keep that exact
    // asymmetry: start-file / end-file report -1 in that case.
    if (p.hasPlayingPos) return static_cast<int>(p.playingPos);
    return playlistPosForEvent(p);
}

QString redactUrl(const QString& url) {
    const int queryStart = url.indexOf(QLatin1Char('?'));
    if (queryStart < 0) return url;
    const QString head = url.left(queryStart);
    const QString query = url.mid(queryStart + 1);
    const int fragment = query.indexOf(QLatin1Char('#'));
    const QString body = fragment < 0 ? query : query.left(fragment);
    const QString tail = fragment < 0 ? QString() : query.mid(fragment);

    static const QSet<QString> secrets{
        QStringLiteral("api_key"),      QStringLiteral("apikey"),
        QStringLiteral("access_token"), QStringLiteral("accesstoken"),
        QStringLiteral("token"),        QStringLiteral("x-emby-token"),
        QStringLiteral("x_emby_token"), QStringLiteral("authorization"),
        QStringLiteral("password"),     QStringLiteral("secret"),
    };
    QStringList parts;
    const QStringList pairs =
        body.split(QLatin1Char('&'), Qt::KeepEmptyParts);
    for (const QString& pair : pairs) {
        const int eq = pair.indexOf(QLatin1Char('='));
        const QString key = eq < 0 ? pair : pair.left(eq);
        const QString value = eq < 0 ? QString() : pair.mid(eq + 1);
        const QString lower = key.toLower();
        if (secrets.contains(lower)) {
            parts << key + QStringLiteral("=***");
        } else if (lower == QLatin1String("playsessionid") ||
                   lower == QLatin1String("deviceid")) {
            parts << key + QLatin1Char('=') + value.left(4) +
                        (value.size() > 4 ? QLatin1String("...")
                                          : QString());
        } else {
            parts << pair;
        }
    }
    return head + QLatin1Char('?') + parts.join(QLatin1Char('&')) + tail;
}

QJsonObject urlSummary(const QString& url) {
    const QUrl parsed(url);
    const QUrlQuery query(parsed);
    QJsonArray keys;
    const QList<QPair<QString, QString>> items =
        query.queryItems(QUrl::FullyDecoded);
    for (const auto& item : items) {
        keys.append(item.first);
    }
    QJsonObject out{
        {QStringLiteral("url_host"), parsed.host()},
        {QStringLiteral("url_path"), parsed.path(QUrl::FullyDecoded)},
        {QStringLiteral("url_query_keys"), keys},
    };
    const QString staticValue =
        query.queryItemValue(QStringLiteral("Static"), QUrl::FullyDecoded);
    if (!staticValue.isEmpty()) {
        out.insert(QStringLiteral("static"),
                   staticValue.compare(QLatin1String("true"),
                                       Qt::CaseInsensitive) == 0);
    }
    return out;
}

QJsonObject videoDiagnostics(const QJsonObject& mediaSource) {
    static const char* const kFields[] = {
        "Codec",         "Profile",       "Level",        "Width",
        "Height",        "BitDepth",      "Bitrate",      "AverageFrameRate",
        "VideoRange",    "VideoType",     "DvProfile",    "DvVersion",
        "ColorTransfer", "ColorPrimaries", "ColorSpace",  "PixelFormat",
        "CodecTag",      "ExtendedVideoType", "ExtendedVideoSubType",
        "ExtendedVideoSubTypeDescription",
    };
    QJsonObject out;
    QJsonArray present;
    const QJsonArray streams =
        mediaSource.value(QStringLiteral("MediaStreams")).toArray();
    for (const QJsonValue& value : streams) {
        const QJsonObject stream = value.toObject();
        if (stream.value(QStringLiteral("Type"))
                .toString()
                .compare(QStringLiteral("Video"), Qt::CaseInsensitive) != 0) {
            continue;
        }
        for (const char* field : kFields) {
            const QString key = QLatin1String(field);
            const QJsonValue fieldValue = stream.value(key);
            if (fieldValue.isUndefined() || fieldValue.isNull()) continue;
            if (fieldValue.isString() && fieldValue.toString().isEmpty()) {
                continue;
            }
            present.append(key);
            out.insert(key, fieldValue);
        }
        break; // first video stream wins, like detectDisplayKind()
    }
    out.insert(QStringLiteral("fields_present"), present);
    return out;
}

QByteArray playbackErrorEventLine(const PlaybackError& error) {
    const QString safeUrl = redactUrl(error.url);
    QJsonObject event = urlSummary(safeUrl);
    event.insert(QStringLiteral("event"), QStringLiteral("playback-error"));
    event.insert(QStringLiteral("stage"), error.stage);
    event.insert(QStringLiteral("code"), error.code);
    const auto put = [&event](const QString& key, const QString& value) {
        if (!value.isEmpty()) event.insert(key, value);
    };
    put(QStringLiteral("reason"), error.reason);
    put(QStringLiteral("mpv_error"), error.mpvError);
    put(QStringLiteral("message"), redactUrl(error.message));
    put(QStringLiteral("url"), safeUrl);
    put(QStringLiteral("item_id"), error.itemId);
    put(QStringLiteral("media_source_id"), error.mediaSourceId);
    put(QStringLiteral("container"), error.container);
    put(QStringLiteral("play_method"), error.playMethod);
    put(QStringLiteral("display_kind"), error.displayKind);
    put(QStringLiteral("hwdec"), error.hwdec);
    event.insert(QStringLiteral("attempt"), error.attempt);
    event.insert(QStringLiteral("max_attempts"), error.maxAttempts);
    event.insert(QStringLiteral("elapsed_ms"),
                 static_cast<double>(error.elapsedMs));
    event.insert(QStringLiteral("dovi_software_decode"),
                 error.doviSoftwareDecode);
    if (!error.video.isEmpty()) {
        event.insert(QStringLiteral("video"), error.video);
    }
    event.insert(QStringLiteral("time_pos"), error.timePos);
    event.insert(QStringLiteral("duration"), error.duration);
    return wrapEvent(event);
}

int playlistIndexOf(const QJsonArray& items, const QJsonObject& current) {
    const QString id = current.value(QStringLiteral("Id")).toString();
    if (!id.isEmpty()) {
        for (int i = 0; i < items.size(); ++i) {
            if (items.at(i).toObject().value(QStringLiteral("Id")).toString() ==
                id) {
                return i;
            }
        }
    }
    const QString seriesId =
        current.value(QStringLiteral("SeriesId")).toString();
    const QJsonValue season = current.value(QStringLiteral("ParentIndexNumber"));
    const QJsonValue episode = current.value(QStringLiteral("IndexNumber"));
    if (seriesId.isEmpty() || !season.isDouble() || !episode.isDouble()) {
        return -1;
    }
    for (int i = 0; i < items.size(); ++i) {
        const QJsonObject o = items.at(i).toObject();
        if (o.value(QStringLiteral("SeriesId")).toString() == seriesId &&
            o.value(QStringLiteral("ParentIndexNumber")) == season &&
            o.value(QStringLiteral("IndexNumber")) == episode) {
            return i;
        }
    }
    return -1;
}

namespace {

QString episodeCode(const QJsonObject& item, bool padded) {
    const QJsonValue season = item.value(QStringLiteral("ParentIndexNumber"));
    const QJsonValue episode = item.value(QStringLiteral("IndexNumber"));
    if (!season.isDouble() || !episode.isDouble()) return {};
    if (padded) {
        return QStringLiteral("S%1E%2")
            .arg(season.toInt(), 2, 10, QLatin1Char('0'))
            .arg(episode.toInt(), 2, 10, QLatin1Char('0'));
    }
    return QStringLiteral("S%1E%2").arg(season.toInt()).arg(episode.toInt());
}

} // namespace

QString itemDisplayTitle(const QJsonObject& item) {
    const QString name = item.value(QStringLiteral("Name")).toString();
    const QString series = item.value(QStringLiteral("SeriesName")).toString();
    if (item.value(QStringLiteral("Type")).toString() ==
            QStringLiteral("Episode") &&
        !series.isEmpty()) {
        const QString code = episodeCode(item, true);
        return code.isEmpty()
                   ? QStringLiteral("%1 · %2").arg(series, name)
                   : QStringLiteral("%1 · %2 %3").arg(series, code, name);
    }
    return name;
}

QString playlistRowTitle(const QJsonObject& item) {
    const QString name = item.value(QStringLiteral("Name")).toString();
    const QString code = episodeCode(item, false);
    return code.isEmpty() ? name
                          : QStringLiteral("%1 · %2").arg(code, name);
}

MediaSourceLabel mediaSourceLabel(const QJsonObject& source) {
    MediaSourceLabel label;
    label.title = source.value(QStringLiteral("Name")).toString();
    if (label.title.isEmpty()) {
        const QString path = source.value(QStringLiteral("Path")).toString();
        const int slash = qMax(path.lastIndexOf(QLatin1Char('/')),
                               path.lastIndexOf(QLatin1Char('\\')));
        label.title = slash >= 0 ? path.mid(slash + 1) : path;
    }
    QStringList parts;
    for (const QJsonValue& v :
         source.value(QStringLiteral("MediaStreams")).toArray()) {
        const QJsonObject stream = v.toObject();
        if (stream.value(QStringLiteral("Type")).toString() !=
            QStringLiteral("Video")) {
            continue;
        }
        const int width = stream.value(QStringLiteral("Width")).toInt(0);
        const int height = stream.value(QStringLiteral("Height")).toInt(0);
        if (width > 0 && height > 0) {
            parts << QStringLiteral("%1\u00D7%2").arg(width).arg(height);
        }
        const QString codec =
            stream.value(QStringLiteral("Codec")).toString().toUpper();
        if (!codec.isEmpty()) parts << codec;
        const QString range =
            stream.value(QStringLiteral("VideoRange")).toString();
        if (!range.isEmpty() && range.compare(QStringLiteral("SDR"),
                                              Qt::CaseInsensitive) != 0) {
            parts << range;
        }
        break;
    }
    const double bitrate = source.value(QStringLiteral("Bitrate")).toDouble(0);
    if (bitrate > 0) {
        parts << QStringLiteral("%1 Mbps")
                     .arg(bitrate / 1000000.0, 0, 'f', 1);
    }
    const double size = source.value(QStringLiteral("Size")).toDouble(0);
    if (size > 0) {
        parts << (size >= 1073741824.0
                      ? QStringLiteral("%1 GB").arg(size / 1073741824.0, 0,
                                                    'f', 1)
                      : QStringLiteral("%1 MB").arg(size / 1048576.0, 0, 'f',
                                                    0));
    }
    label.detail = parts.join(QStringLiteral(" \u00B7 "));
    return label;
}

QJsonObject preferredMediaSource(const QJsonArray& sources,
                                 const QString& rules) {
    if (sources.isEmpty()) return {};
    const QStringList keywords = rules.toLower().split(QLatin1Char(','));
    for (QString keyword : keywords) {
        keyword = keyword.trimmed();
        if (keyword.isEmpty()) continue;
        for (const QJsonValue& v : sources) {
            const QJsonObject source = v.toObject();
            const QString haystack =
                (source.value(QStringLiteral("Name")).toString() +
                 QLatin1Char(' ') +
                 source.value(QStringLiteral("Path")).toString())
                    .toLower();
            if (haystack.contains(keyword)) return source;
        }
    }
    return sources.first().toObject();
}

int preferredStreamIndex(const QJsonObject& mediaSource, const QString& type,
                         const QString& language, int fallbackIndex,
                         int excludeIndex) {
    QVector<QJsonObject> streams;
    for (const QJsonValue& v :
         mediaSource.value(QStringLiteral("MediaStreams")).toArray()) {
        const QJsonObject s = v.toObject();
        if (s.value(QStringLiteral("Type")).toString() != type) continue;
        if (excludeIndex >= 0 &&
            s.value(QStringLiteral("Index")).toInt(-1) == excludeIndex) {
            continue;
        }
        streams.push_back(s);
    }
    if (streams.isEmpty()) return -1;
    const QString requested = language.trimmed().toLower();
    if (!requested.isEmpty()) {
        for (const QJsonObject& s : streams) {
            const QString candidate =
                s.value(QStringLiteral("Language")).toString().toLower();
            if (candidate.isEmpty()) continue;
            if (candidate == requested || candidate.startsWith(requested) ||
                requested.startsWith(candidate)) {
                return s.value(QStringLiteral("Index")).toInt(-1);
            }
        }
    }
    if (fallbackIndex >= 0) {
        for (const QJsonObject& s : streams) {
            if (s.value(QStringLiteral("Index")).toInt(-1) == fallbackIndex) {
                return fallbackIndex;
            }
        }
    }
    for (const QJsonObject& s : streams) {
        if (s.value(QStringLiteral("IsDefault")).toBool(false)) {
            return s.value(QStringLiteral("Index")).toInt(-1);
        }
    }
    return streams.first().value(QStringLiteral("Index")).toInt(-1);
}

InitialTrackSelection preferredTrackSelection(const QJsonObject& mediaSource,
                                              const QJsonObject& options) {
    InitialTrackSelection selection;
    selection.audioStreamIndex = preferredStreamIndex(
        mediaSource, QStringLiteral("Audio"),
        options.value(QStringLiteral("preferredAudioLanguage")).toString(),
        mediaSource.value(QStringLiteral("DefaultAudioStreamIndex")).toInt(-1));
    selection.subtitleStreamIndex = preferredStreamIndex(
        mediaSource, QStringLiteral("Subtitle"),
        options.value(QStringLiteral("preferredSubtitleLanguage")).toString(),
        mediaSource.value(QStringLiteral("DefaultSubtitleStreamIndex"))
            .toInt(-1));
    // The protocol carries an explicit secondary-subtitle stream index
    // (initialSecondarySubtitleStreamIndex); there is no
    // "secondarySubtitles" / "preferredSecondarySubtitleLanguage" field.
    // Read it directly (as initialTrackSelection() does) so a user's
    // secondary subtitle survives an item switch, and keep it distinct from
    // the primary subtitle.
    selection.secondarySubtitleStreamIndex =
        options.value(QStringLiteral("initialSecondarySubtitleStreamIndex"))
            .toInt(-1);
    if (selection.secondarySubtitleStreamIndex ==
        selection.subtitleStreamIndex) {
        selection.secondarySubtitleStreamIndex = -1;
    }
    return selection;
}

} // namespace seal
