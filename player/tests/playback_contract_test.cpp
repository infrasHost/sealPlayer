#include "emby_stream.h"
#include "playback_contract.h"
#include "startup_data.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QtTest>

using namespace seal;

namespace {

QVariant lastOptionValue(const QVector<MpvOption>& options,
                         const QString& name) {
    QVariant value;
    for (const MpvOption& option : options) {
        if (option.name == name) value = option.value;
    }
    return value;
}

int optionCount(const QVector<MpvOption>& options, const QString& name) {
    int count = 0;
    for (const MpvOption& option : options) {
        if (option.name == name) ++count;
    }
    return count;
}

QJsonObject decodeTrackEvent(const QByteArray& line) {
    const QByteArray prefix("HILLS_MPV_EVENT:");
    if (!line.startsWith(prefix) || !line.endsWith('\n')) return {};
    const QByteArray json = line.mid(prefix.size(),
                                     line.size() - prefix.size() - 1);
    return QJsonDocument::fromJson(json).object();
}

} // namespace

class PlaybackContractTest : public QObject {
    Q_OBJECT

private slots:
    void startupParsesPlaybackOptions();
    void mapsStructuredOptionsAndBlocksProtectedCustomOptions();
    void introRangeUsesHalfOpenBoundsAndOnlySkipsOnce();
    void dualSubtitleSelectionAndTrackEventsRemainDistinct();
};

void PlaybackContractTest::startupParsesPlaybackOptions() {
    const QString json = QString::fromUtf8(R"json(
{
  "playerConfig": {
    "embyServerUrl": "https://media.example",
    "embyUserId": "user",
    "accessToken": "token",
    "deviceId": "device"
  },
  "playbackData": {
    "ItemId": "item",
    "MediaSourceId": "source",
    "PlaySessionId": "session",
    "StartPositionTicks": 120000000,
    "MediaSources": [{"Id": "source"}]
  },
  "playbackOptions": {
    "hardwareDecode": "auto-safe",
    "initialAudioStreamIndex": 2,
    "initialSubtitleStreamIndex": 4,
    "initialSecondarySubtitleStreamIndex": 5,
    "autoSkipIntro": true
  }
}
)json");

    const StartupData startup = StartupData::parse(json);
    QCOMPARE(startup.itemId(), QStringLiteral("item"));
    QCOMPARE(startup.mediaSourceId(), QStringLiteral("source"));
    QCOMPARE(startup.startPositionTicks(), qint64(120000000));
    QCOMPARE(startup.playbackOptions
                 .value(QStringLiteral("initialSecondarySubtitleStreamIndex"))
                 .toInt(),
             5);
    QVERIFY(startup.playbackOptions.value(QStringLiteral("autoSkipIntro"))
                .toBool());
}

void PlaybackContractTest::mapsStructuredOptionsAndBlocksProtectedCustomOptions() {
    const QJsonObject custom{
        {QStringLiteral("vo"), QStringLiteral("gpu-next")},
        {QStringLiteral("scale"), QStringLiteral("bilinear")},
        {QStringLiteral("scripts"), QStringLiteral("evil.lua")},
        {QStringLiteral("http-header-fields"),
         QStringLiteral("X-Emby-Token: stolen")},
        {QStringLiteral("input-ipc-server"), QStringLiteral("pipe")},
        {QStringLiteral("volume-max"), QStringLiteral("130")},
    };
    const QJsonObject options{
        {QStringLiteral("hardwareDecode"), QStringLiteral("d3d11va-copy")},
        {QStringLiteral("rendererPreset"), QStringLiteral("quality")},
        {QStringLiteral("cacheMegabytes"), 5000},
        {QStringLiteral("cacheSeconds"), -10},
        {QStringLiteral("forceStereo"), true},
        {QStringLiteral("httpProxy"), QStringLiteral("http://127.0.0.1:7890")},
        {QStringLiteral("ignoreCertificateErrors"), true},
        {QStringLiteral("extraMpvOptions"), custom},
    };

    const QVector<MpvOption> mapped = buildPlaybackMpvOptions(options);
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("vo")).toString(),
             QStringLiteral("libmpv"));
    QCOMPARE(optionCount(mapped, QStringLiteral("vo")), 1);
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("hwdec")).toString(),
             QStringLiteral("d3d11va-copy"));
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("scale")).toString(),
             QStringLiteral("ewa_lanczossharp"));
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("demuxer-max-bytes"))
                 .toString(),
             QStringLiteral("4096MiB"));
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("cache-secs")).toInt(), 0);
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("audio-channels"))
                 .toString(),
             QStringLiteral("stereo"));
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("tls-verify")).toString(),
             QStringLiteral("no"));
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("volume-max")).toString(),
             QStringLiteral("130"));
    QCOMPARE(optionCount(mapped, QStringLiteral("scripts")), 0);
    QCOMPARE(optionCount(mapped, QStringLiteral("http-header-fields")), 0);
    QCOMPARE(optionCount(mapped, QStringLiteral("input-ipc-server")), 0);
}

void PlaybackContractTest::introRangeUsesHalfOpenBoundsAndOnlySkipsOnce() {
    const IntroSkipRange range = introSkipRangeFromOptions(
        QJsonObject{{QStringLiteral("introStartSeconds"), 60.0},
                    {QStringLiteral("introEndSeconds"), 120.0}});
    QVERIFY(range.isValid());
    QVERIFY(!shouldSkipIntro(range, 59.999, false));
    QVERIFY(shouldSkipIntro(range, 60.0, false));
    QVERIFY(shouldSkipIntro(range, 119.999, false));
    QVERIFY(!shouldSkipIntro(range, 120.0, false));
    QVERIFY(!shouldSkipIntro(range, 80.0, true));
}

void PlaybackContractTest::dualSubtitleSelectionAndTrackEventsRemainDistinct() {
    const QJsonObject source{
        {QStringLiteral("DefaultAudioStreamIndex"), 2},
        {QStringLiteral("MediaStreams"),
         QJsonArray{
             QJsonObject{{QStringLiteral("Index"), 2},
                         {QStringLiteral("Type"), QStringLiteral("Audio")},
                         {QStringLiteral("Language"), QStringLiteral("jpn")}},
             QJsonObject{{QStringLiteral("Index"), 4},
                         {QStringLiteral("Type"), QStringLiteral("Subtitle")},
                         {QStringLiteral("Language"), QStringLiteral("zh")}},
             QJsonObject{{QStringLiteral("Index"), 5},
                         {QStringLiteral("Type"), QStringLiteral("Subtitle")},
                         {QStringLiteral("Language"), QStringLiteral("en")}},
         }},
    };
    const QJsonObject options{
        {QStringLiteral("initialSubtitleStreamIndex"), 4},
        {QStringLiteral("initialSecondarySubtitleStreamIndex"), 5},
    };

    const InitialTrackSelection selection =
        initialTrackSelection(source, options);
    QCOMPARE(selection.audioStreamIndex, 2);
    QCOMPARE(selection.subtitleStreamIndex, 4);
    QCOMPARE(selection.secondarySubtitleStreamIndex, 5);
    QCOMPARE(EmbyStream::audioTracks(source).size(), 1);
    const QVector<TrackInfo> subtitles = EmbyStream::subtitleTracks(source);
    QCOMPARE(subtitles.size(), 2);
    QCOMPARE(subtitles.at(0).index, 4);
    QCOMPARE(subtitles.at(1).index, 5);

    const QJsonObject audio =
        decodeTrackEvent(trackEventLine(QStringLiteral("audio-track"), 2));
    const QJsonObject primary = decodeTrackEvent(
        trackEventLine(QStringLiteral("subtitle-track"), 4));
    const QJsonObject secondary = decodeTrackEvent(
        trackEventLine(QStringLiteral("secondary-subtitle-track"), 5));
    QCOMPARE(audio.value(QStringLiteral("event")).toString(),
             QStringLiteral("audio-track"));
    QCOMPARE(audio.value(QStringLiteral("emby_index")).toInt(), 2);
    QCOMPARE(primary.value(QStringLiteral("event")).toString(),
             QStringLiteral("subtitle-track"));
    QCOMPARE(primary.value(QStringLiteral("emby_index")).toInt(), 4);
    QCOMPARE(secondary.value(QStringLiteral("event")).toString(),
             QStringLiteral("secondary-subtitle-track"));
    QCOMPARE(secondary.value(QStringLiteral("emby_index")).toInt(), 5);
}

QTEST_APPLESS_MAIN(PlaybackContractTest)

#include "playback_contract_test.moc"
