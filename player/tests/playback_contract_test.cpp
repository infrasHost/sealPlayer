#include "danmaku_contract.h"
#include "emby_stream.h"
#include "online_subtitle_contract.h"
#include "playback_contract.h"
#include "playlist_model.h"
#include "render_contract.h"
#include "shell_reporter.h"
#include "startup_data.h"

#include <QFile>
#include <QElapsedTimer>
#include <QJsonArray>
#include <QJsonDocument>
#include <QTemporaryDir>
#include <QUrl>
#include <QUrlQuery>
#include <QtEndian>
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
    void playlistLocatesCurrentByIdThenByEpisodeNumbers();
    void preferredSourceAndTracksFollowShellRules();
    void itemChangedEventCarriesSessionIdentifiers();
    void introRangeAndTitlesComeFromItemDto();
    void skipStateFollowsRangesAndMode();
    void onlineSubtitleParsersFollowProviderApis();
    void danmakuXmlRoundTripsAndParses();
    void danmakuApiParsersFollowDandanplayFormat();
    void danmakuSettingsClampAndPersist();
    void renderPolicyDetectsDynamicRangeAndMapsToMpvOptions();
    void mpvConfigIsIncludedOnlyWhenTheFileExists();
    void diskCacheMapsToMpvOptions();
    void directLinkPolicyChoosesStrmAndLiveChannelUrls();
    void transcodingUrlIsNeverUsed();
    void theAuthTokenIsOnlySentToTheEmbyServer();
    void structuredMpvOptionsAreProtectedFromCustomOverrides();
    void directLinkTokenIsOnlyAddedForSameServerUrls();
    void danmakuXmlIsParsedInAscendingTimeOrder();
    void errorEventLineUsesTheHillsPrefixAndCompactJson();
    void errorEventLineRedactsApiKeyAndToken();
    void urlSummarySplitsHostPathAndNonSecretQuery();
    void errorEventLineCarriesDiagnostics();
    void videoDiagnosticsReportsWhichFieldsArePresent();
    void ordinaryItemUsesDirectStreamUrlVerbatim();
    void networkResilienceOptionsAreStructuredAndProtected();
    void streamBufferSizeCoversInterleavedReads();
    void splitAudioConnectionOnlyForMp4Family();
    void stallTimeoutMessageNamesThePosition();
    // PR1 scaffolding: shared envelope, raw-event encoders, ShellReporter.
    void wrapEventDefinesTheSingleEnvelope();
    void settingsChangedEventLineHasTheExpectedShape();
    void rawEventLinesMatchTheLuaGoldenBaseline();
    void endFileReasonMapsMpvCodesToStrings();
    void endFileOmitsErrorWhenThereIsNone();
    void windowChangedEncoderMatchesTheInlineWriter();
    void reporterWritesWholeLinesThroughTheInjectedWriter();
    void reporterFlushesPendingTimePosBeforeOtherEvents();
    void reporterThrottlesTimePosAndKeepsTheNewestValue();
    void reporterFlushesPendingTimePosOnDestruction();
    // PR3 wiring: the two playlist_pos priority rules and end-file error.
    void playlistPosPriorityMatchesTheRetiredLuaRules();
    void endFileErrorIsAStringAndReasonIsMapped();
    // S1: stdin startup frame (decodeStartupFrame pure helper).
    void startupFrameDecodesValidJson();
    void startupFrameRejectsShortHeader();
    void startupFrameRejectsOversizedLength();
    void startupFrameRejectsBodyLengthMismatch();
    void startupFrameRejectsMalformedJson();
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
        {QStringLiteral("cache-on-disk"), QStringLiteral("yes")},
        {QStringLiteral("demuxer-cache-dir"), QStringLiteral("C:/evil")},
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
    // Default (non-compatibility) presets draw with gpu-next into a native
    // window; a custom "vo" can never replace it.
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("vo")).toString(),
             QStringLiteral("gpu-next"));
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("gpu-context")).toString(),
             QStringLiteral("d3d11"));
    QCOMPARE(optionCount(mapped, QStringLiteral("vo")), 1);
    QVERIFY(usesNativeVideoOutput(options));

    QJsonObject compatibility = options;
    compatibility.insert(QStringLiteral("rendererPreset"),
                         QStringLiteral("compatibility"));
    QVERIFY(!usesNativeVideoOutput(compatibility));
    QCOMPARE(lastOptionValue(buildPlaybackMpvOptions(compatibility),
                             QStringLiteral("vo")).toString(),
             QStringLiteral("libmpv"));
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
    // volume-max is a structured, player-controlled property now: a custom
    // entry is filtered out by the whitelist instead of being appended.
    QCOMPARE(optionCount(mapped, QStringLiteral("volume-max")), 0);
    QCOMPARE(optionCount(mapped, QStringLiteral("scripts")), 0);
    QCOMPARE(optionCount(mapped, QStringLiteral("http-header-fields")), 0);
    QCOMPARE(optionCount(mapped, QStringLiteral("input-ipc-server")), 0);
    // The disk cache is a structured setting: the user cannot turn it on or
    // redirect it.
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("cache-on-disk")).toString(),
             QStringLiteral("no"));
    QCOMPARE(optionCount(mapped, QStringLiteral("demuxer-cache-dir")), 0);
    QCOMPARE(optionCount(mapped, QStringLiteral("sub-fonts-dir")), 0);
    QCOMPARE(lastOptionValue(
                 buildPlaybackMpvOptions(QJsonObject{
                     {QStringLiteral("subFontsDir"),
                      QStringLiteral("C:/Users/me/AppData/sealPlayer/fonts")}}),
                 QStringLiteral("sub-fonts-dir"))
                 .toString(),
             QStringLiteral("C:/Users/me/AppData/sealPlayer/fonts"));
    // Logging is quiet by default and never writes a file.
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("msg-level")).toString(),
             QStringLiteral("all=warn"));
    QCOMPARE(optionCount(mapped, QStringLiteral("log-file")), 0);

    // Shell-enabled debug log: one file per launch under logDir.
    const QVector<MpvOption> logged = buildPlaybackMpvOptions(QJsonObject{
        {QStringLiteral("mpvLogEnabled"), true},
        {QStringLiteral("logDir"), QStringLiteral("C:/logs/player")},
    });
    QCOMPARE(lastOptionValue(logged, QStringLiteral("msg-level")).toString(),
             QStringLiteral("all=debug"));
    QVERIFY(lastOptionValue(logged, QStringLiteral("log-file"))
                .toString()
                .startsWith(QStringLiteral("C:/logs/player/")));
    QCOMPARE(mpvLogFilePath(QStringLiteral("C:/logs/player"),
                            QDateTime(QDate(2026, 9, 14), QTime(6, 5, 4))),
             QStringLiteral("C:/logs/player/26-09-14_06-05-04.log"));
    // Enabled without a directory: level only.
    QCOMPARE(optionCount(buildPlaybackMpvOptions(QJsonObject{
                             {QStringLiteral("mpvLogEnabled"), true}}),
                         QStringLiteral("log-file")),
             0);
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

namespace {

QJsonObject episode(const QString& id, int season, int number,
                    const QString& name = QStringLiteral("Ep")) {
    return QJsonObject{
        {QStringLiteral("Id"), id},
        {QStringLiteral("Name"), name},
        {QStringLiteral("Type"), QStringLiteral("Episode")},
        {QStringLiteral("SeriesId"), QStringLiteral("series")},
        {QStringLiteral("SeriesName"), QStringLiteral("Show")},
        {QStringLiteral("ParentIndexNumber"), season},
        {QStringLiteral("IndexNumber"), number},
        {QStringLiteral("RunTimeTicks"), 25200000000.0},
    };
}

} // namespace

void PlaybackContractTest::playlistLocatesCurrentByIdThenByEpisodeNumbers() {
    const QJsonArray items{episode(QStringLiteral("a"), 1, 1),
                           episode(QStringLiteral("b"), 1, 2),
                           episode(QStringLiteral("c"), 2, 1)};
    QCOMPARE(playlistIndexOf(items, episode(QStringLiteral("b"), 9, 9)), 1);
    // Unknown id falls back to series/season/episode numbers (a refreshed
    // list from the server vs. the stub synthesized from the payload).
    QCOMPARE(playlistIndexOf(items, episode(QStringLiteral("zzz"), 2, 1)), 2);
    QCOMPARE(playlistIndexOf(items, episode(QStringLiteral("zzz"), 3, 1)), -1);
    QCOMPARE(playlistIndexOf(items, QJsonObject{}), -1);

    PlaylistModel model;
    model.setItems(items);
    model.setCurrentItem(episode(QStringLiteral("b"), 1, 2));
    QCOMPARE(model.count(), 3);
    QCOMPARE(model.currentIndex(), 1);
    QVERIFY(model.hasNext());
    QVERIFY(model.hasPrevious());
    QCOMPARE(model.itemAt(model.currentIndex() + 1)
                 .value(QStringLiteral("Id"))
                 .toString(),
             QStringLiteral("c"));
    QCOMPARE(model.data(model.index(1), PlaylistModel::TitleRole).toString(),
             QStringLiteral("S1E2 \u00B7 Ep"));
    QCOMPARE(model.data(model.index(1), PlaylistModel::RuntimeRole).toString(),
             QStringLiteral("42 min"));
    QVERIFY(model.data(model.index(1), PlaylistModel::IsCurrentRole).toBool());
    QVERIFY(!model.data(model.index(0), PlaylistModel::IsCurrentRole).toBool());

    // Replacing the list (server refresh) keeps the playing episode current.
    model.setItems(QJsonArray{episode(QStringLiteral("x"), 1, 1),
                              episode(QStringLiteral("y"), 1, 2),
                              episode(QStringLiteral("z"), 1, 3)});
    QCOMPARE(model.currentIndex(), 1);
    model.setCurrentItem(episode(QStringLiteral("z"), 1, 3));
    QVERIFY(!model.hasNext());
    QVERIFY(model.hasPrevious());
}

void PlaybackContractTest::preferredSourceAndTracksFollowShellRules() {
    const QJsonArray sources{
        QJsonObject{{QStringLiteral("Id"), QStringLiteral("s1")},
                    {QStringLiteral("Name"), QStringLiteral("1080p WEB")},
                    {QStringLiteral("Path"), QStringLiteral("/a/b.mkv")}},
        QJsonObject{{QStringLiteral("Id"), QStringLiteral("s2")},
                    {QStringLiteral("Name"), QStringLiteral("2160p HDR")},
                    {QStringLiteral("Path"), QStringLiteral("/a/4k.mkv")}},
    };
    QCOMPARE(preferredMediaSource(sources, QStringLiteral("remux, 4K"))
                 .value(QStringLiteral("Id"))
                 .toString(),
             QStringLiteral("s2"));
    QCOMPARE(preferredMediaSource(sources, QString())
                 .value(QStringLiteral("Id"))
                 .toString(),
             QStringLiteral("s1"));
    QVERIFY(preferredMediaSource(QJsonArray{}, QStringLiteral("x")).isEmpty());

    const MediaSourceLabel label = mediaSourceLabel(QJsonObject{
        {QStringLiteral("Path"), QStringLiteral("D:/media/Film.2160p.mkv")},
        {QStringLiteral("Bitrate"), 12345678},
        {QStringLiteral("Size"), 4831838208.0},
        {QStringLiteral("MediaStreams"),
         QJsonArray{QJsonObject{{QStringLiteral("Type"), QStringLiteral("Video")},
                                {QStringLiteral("Width"), 3840},
                                {QStringLiteral("Height"), 2160},
                                {QStringLiteral("Codec"), QStringLiteral("hevc")},
                                {QStringLiteral("VideoRange"), QStringLiteral("HDR")}}}},
    });
    QCOMPARE(label.title, QStringLiteral("Film.2160p.mkv"));
    QCOMPARE(label.detail,
             QStringLiteral("3840×2160 · HEVC · HDR · 12.3 Mbps · 4.5 GB"));

    const QJsonObject source{
        {QStringLiteral("DefaultAudioStreamIndex"), 2},
        {QStringLiteral("DefaultSubtitleStreamIndex"), 3},
        {QStringLiteral("MediaStreams"),
         QJsonArray{
             QJsonObject{{QStringLiteral("Index"), 0},
                         {QStringLiteral("Type"), QStringLiteral("Video")}},
             QJsonObject{{QStringLiteral("Index"), 1},
                         {QStringLiteral("Type"), QStringLiteral("Audio")},
                         {QStringLiteral("Language"), QStringLiteral("jpn")}},
             QJsonObject{{QStringLiteral("Index"), 2},
                         {QStringLiteral("Type"), QStringLiteral("Audio")},
                         {QStringLiteral("Language"), QStringLiteral("eng")},
                         {QStringLiteral("IsDefault"), true}},
             QJsonObject{{QStringLiteral("Index"), 3},
                         {QStringLiteral("Type"), QStringLiteral("Subtitle")},
                         {QStringLiteral("Language"), QStringLiteral("eng")}},
             QJsonObject{{QStringLiteral("Index"), 4},
                         {QStringLiteral("Type"), QStringLiteral("Subtitle")},
                         {QStringLiteral("Language"), QStringLiteral("chi")}},
             QJsonObject{{QStringLiteral("Index"), 5},
                         {QStringLiteral("Type"), QStringLiteral("Subtitle")},
                         {QStringLiteral("Language"), QStringLiteral("zho")}},
         }},
    };
    const InitialTrackSelection selection = preferredTrackSelection(
        source, QJsonObject{
                    {QStringLiteral("preferredAudioLanguage"),
                     QStringLiteral("jp")},
                    {QStringLiteral("preferredSubtitleLanguage"),
                     QStringLiteral("chi")},
                    // The protocol carries an explicit secondary-subtitle
                    // stream index, not a "secondarySubtitles" flag / language.
                    {QStringLiteral("initialSecondarySubtitleStreamIndex"), 3},
                });
    QCOMPARE(selection.audioStreamIndex, 1);   // "jpn" starts with "jp"
    QCOMPARE(selection.subtitleStreamIndex, 4);
    QCOMPARE(selection.secondarySubtitleStreamIndex, 3);

    // A secondary index equal to the primary subtitle is dropped so primary
    // and secondary subtitles are never the same track.
    const InitialTrackSelection colliding = preferredTrackSelection(
        source, QJsonObject{
                    {QStringLiteral("preferredSubtitleLanguage"),
                     QStringLiteral("chi")},
                    {QStringLiteral("initialSecondarySubtitleStreamIndex"), 4},
                });
    QCOMPARE(colliding.subtitleStreamIndex, 4);
    QCOMPARE(colliding.secondarySubtitleStreamIndex, -1);

    // No language preference → source defaults; unknown language → default.
    const InitialTrackSelection defaults =
        preferredTrackSelection(source, QJsonObject{});
    QCOMPARE(defaults.audioStreamIndex, 2);
    QCOMPARE(defaults.subtitleStreamIndex, 3);
    QCOMPARE(defaults.secondarySubtitleStreamIndex, -1);
    QCOMPARE(preferredStreamIndex(source, QStringLiteral("Audio"),
                                  QStringLiteral("kor"), -1),
             2); // IsDefault wins when nothing matches
    QCOMPARE(preferredStreamIndex(QJsonObject{}, QStringLiteral("Audio"),
                                  QStringLiteral("eng"), 7),
             -1);
}

void PlaybackContractTest::itemChangedEventCarriesSessionIdentifiers() {
    ItemChange change;
    change.itemId = QStringLiteral("ep2");
    change.mediaSourceId = QStringLiteral("src2");
    change.playSessionId = QStringLiteral("ps2");
    change.playMethod = QStringLiteral("DirectPlay");
    change.runTimeTicks = 12000000000LL;
    change.audioStreamIndex = 1;
    change.subtitleStreamIndex = -1;
    const QJsonObject event = decodeTrackEvent(itemChangedEventLine(change));
    QCOMPARE(event.value(QStringLiteral("event")).toString(),
             QStringLiteral("item-changed"));
    QCOMPARE(event.value(QStringLiteral("item_id")).toString(),
             QStringLiteral("ep2"));
    QCOMPARE(event.value(QStringLiteral("media_source_id")).toString(),
             QStringLiteral("src2"));
    QCOMPARE(event.value(QStringLiteral("play_session_id")).toString(),
             QStringLiteral("ps2"));
    QCOMPARE(event.value(QStringLiteral("play_method")).toString(),
             QStringLiteral("DirectPlay"));
    QCOMPARE(static_cast<qint64>(
                 event.value(QStringLiteral("run_time_ticks")).toDouble()),
             12000000000LL);
    QCOMPARE(event.value(QStringLiteral("audio_index")).toInt(), 1);
    QCOMPARE(event.value(QStringLiteral("subtitle_index")).toInt(), -1);

    const QJsonObject route = decodeTrackEvent(routeChangedEventLine(
        QStringLiteral("lan"), QStringLiteral("http://10.0.0.2:8096")));
    QCOMPARE(route.value(QStringLiteral("event")).toString(),
             QStringLiteral("route-changed"));
    QCOMPARE(route.value(QStringLiteral("route_id")).toString(),
             QStringLiteral("lan"));
    QCOMPARE(route.value(QStringLiteral("url")).toString(),
             QStringLiteral("http://10.0.0.2:8096"));

    // Startup carries the route list and the selected id.
    const StartupData routed = StartupData::parse(QString::fromUtf8(R"json(
{"playerConfig": {"embyServerUrl": "http://10.0.0.2:8096", "embyUserId": "u",
  "accessToken": "t", "deviceId": "d",
  "serverRoutes": [{"id": "", "name": "", "url": "http://main"},
                   {"id": "lan", "name": "LAN", "url": "http://10.0.0.2:8096"}],
  "selectedRouteId": "lan"},
 "playbackData": {"ItemId": "i", "MediaSourceId": "s", "MediaSources": []},
 "playbackOptions": {}})json"));
    QCOMPARE(routed.config.serverRoutes.size(), 2);
    QCOMPARE(routed.config.selectedRouteId, QStringLiteral("lan"));
}

void PlaybackContractTest::introRangeAndTitlesComeFromItemDto() {
    QJsonObject item = episode(QStringLiteral("e"), 1, 2, QStringLiteral("Pilot"));
    item.insert(QStringLiteral("Chapters"),
                QJsonArray{
                    QJsonObject{{QStringLiteral("Name"), QStringLiteral("Intro")},
                                {QStringLiteral("MarkerType"),
                                 QStringLiteral("IntroStart")},
                                {QStringLiteral("StartPositionTicks"),
                                 300000000.0}},
                    QJsonObject{{QStringLiteral("MarkerType"),
                                 QStringLiteral("IntroEnd")},
                                {QStringLiteral("StartPositionTicks"),
                                 900000000.0}},
                });
    const IntroSkipRange range = introSkipRangeFromItem(item);
    QVERIFY(range.isValid());
    QCOMPARE(range.startSeconds, 30.0);
    QCOMPARE(range.endSeconds, 90.0);
    QVERIFY(!introSkipRangeFromItem(QJsonObject{}).isValid());

    QCOMPARE(itemDisplayTitle(item),
             QStringLiteral("Show \u00B7 S01E02 Pilot"));
    QCOMPARE(playlistRowTitle(item), QStringLiteral("S1E2 \u00B7 Pilot"));
    QCOMPARE(itemDisplayTitle(QJsonObject{{QStringLiteral("Name"),
                                           QStringLiteral("Film")},
                                          {QStringLiteral("Type"),
                                           QStringLiteral("Movie")}}),
             QStringLiteral("Film"));

    // StartupData surfaces the shipped episodes and device profile.
    const StartupData startup = StartupData::parse(QString::fromUtf8(R"json(
{
  "playerConfig": {"embyServerUrl": "https://s", "embyUserId": "u",
                   "accessToken": "t", "deviceId": "d",
                   "deviceProfile": {"MaxStreamingBitrate": 120000000}},
  "playbackData": {"ItemId": "e", "MediaSourceId": "m",
                   "MediaSources": [{"Id": "m"}],
                   "Episodes": [{"Id": "e"}, {"Id": "f"}]}
}
)json"));
    QCOMPARE(startup.episodes().size(), 2);
    QCOMPARE(startup.config.deviceProfile
                 .value(QStringLiteral("MaxStreamingBitrate"))
                 .toInt(),
             120000000);
}

void PlaybackContractTest::skipStateFollowsRangesAndMode() {
    using M = SkipMode;
    using S = SkipState;
    // Intro 30–90 s, outro from 1300 s of a 1400 s file (manual encoding is
    // -(N+1) = -101 for a 100 s outro).
    QCOMPARE(evaluateSkipState(10, 1400, 30, 90, -101, M::ShowButton, false, false),
             S::None);
    QCOMPARE(evaluateSkipState(30, 1400, 30, 90, -101, M::ShowButton, false, false),
             S::IntroButton);
    QCOMPARE(evaluateSkipState(60, 1400, 30, 90, -101, M::AutoSkip, false, false),
             S::IntroCountdown);
    QCOMPARE(evaluateSkipState(60, 1400, 30, 90, -101, M::AutoSkip, true, false),
             S::None); // already skipped / cancelled
    QCOMPARE(evaluateSkipState(90, 1400, 30, 90, -101, M::ShowButton, false, false),
             S::None); // half-open [start, end)
    QCOMPARE(evaluateSkipState(1300, 1400, 30, 90, -101, M::ShowButton, false, false),
             S::OutroButton);
    QCOMPARE(evaluateSkipState(1350, 1400, 30, 90, -101, M::AutoSkip, false, true),
             S::None);
    // Server CreditsStart marker is an absolute position.
    QCOMPARE(evaluateSkipState(1320, 1400, -1, -1, 1310, M::AutoSkip, false, false),
             S::OutroCountdown);
    QCOMPARE(evaluateSkipState(60, 1400, 30, 90, 1310, M::Off, false, false),
             S::None);
    // Unknown duration: outro cannot resolve, intro still can.
    QCOMPARE(evaluateSkipState(60, 0, 30, 90, -101, M::ShowButton, false, false),
             S::IntroButton);
    QCOMPARE(evaluateSkipState(60, 0, -1, -1, -101, M::ShowButton, false, false),
             S::None);
}

void PlaybackContractTest::onlineSubtitleParsersFollowProviderApis() {
    // --- OpenSubtitles REST v1: GET /api/v1/subtitles ------------------------
    const QJsonObject osBody = QJsonDocument::fromJson(R"json({
      "total_pages": 3, "page": 1, "per_page": 60, "total_count": 120,
      "data": [
        {"id": "9000", "type": "subtitle", "attributes": {
           "subtitle_id": "9000", "language": "zh-CN", "download_count": 321,
           "format": "srt", "release": "Show.S01E02.1080p.WEB", "comments": "synced",
           "feature_details": {"title": "Show", "year": 2020, "season_number": 1,
                               "episode_number": 2, "parent_title": "Show"},
           "related_links": [{"label": "All subtitles", "url": "https://x",
                              "img_url": "https://img/poster.jpg"}],
           "files": [{"file_id": 12345, "cd_number": 1, "file_name": "show.srt"}]}},
        {"id": "9001", "type": "subtitle", "attributes": {
           "language": "en", "format": "srt", "files": []}}
      ]})json").object();
    const OnlineSubtitleSearchPage os = parseOpenSubtitlesSearch(osBody);
    QVERIFY(os.error.isEmpty());
    QCOMPARE(os.results.size(), 1); // the row without files is skipped
    QCOMPARE(os.results[0].provider, 0);
    QCOMPARE(os.results[0].id, QStringLiteral("9000"));
    QCOMPARE(os.results[0].title, QStringLiteral("Show.S01E02.1080p.WEB"));
    QCOMPARE(os.results[0].comments, QStringLiteral("synced"));
    QCOMPARE(os.results[0].subtitleFormat, QStringLiteral("srt"));
    QCOMPARE(os.results[0].language, QStringLiteral("zh-CN"));
    QCOMPARE(os.results[0].downloadCount, 321);
    QCOMPARE(os.results[0].imageUrl, QStringLiteral("https://img/poster.jpg"));
    QCOMPARE(os.results[0].files.size(), 1);
    QCOMPARE(os.results[0].files[0].id, QStringLiteral("12345"));
    QCOMPARE(os.results[0].files[0].fileName, QStringLiteral("show.srt"));
    QVERIFY(os.hasMore);
    // An API error body carries `message` and no `data`.
    const OnlineSubtitleSearchPage osError = parseOpenSubtitlesSearch(
        QJsonObject{{QStringLiteral("message"), QStringLiteral("You cannot consume this service")}});
    QCOMPARE(osError.error, QStringLiteral("You cannot consume this service"));
    QVERIFY(osError.results.isEmpty());

    // POST /api/v1/download
    const OnlineSubtitleDownloadLink link = parseOpenSubtitlesDownload(
        QJsonDocument::fromJson(R"json({"link": "https://dl/x.srt", "file_name": "x.srt",
                                       "requests": 1, "remaining": 4})json").object());
    QCOMPARE(link.link, QStringLiteral("https://dl/x.srt"));
    QCOMPARE(link.fileName, QStringLiteral("x.srt"));
    QVERIFY(link.error.isEmpty());
    const OnlineSubtitleDownloadLink quota = parseOpenSubtitlesDownload(
        QJsonDocument::fromJson(R"json({"message": "You have downloaded your allowed 5 subtitles"})json").object());
    QVERIFY(quota.link.isEmpty());
    QCOMPARE(quota.error, QStringLiteral("You have downloaded your allowed 5 subtitles"));

    // --- ASSRT: GET /v1/sub/search -------------------------------------------
    const QJsonObject assrtBody = QJsonDocument::fromJson(R"json({
      "status": 0, "sub": {"action": "search", "keyword": "big", "result": "succeed",
        "subs": [
          {"native_name": "老大哥（美版） 第17季第26集/Big Brother US S17E26",
           "videoname": "big.brother.us.s17e26.720p.hdtv.x264-bajskorv", "revision": 0,
           "subtype": "VobSub", "upload_time": "2015-08-21 22:11:00", "vote_score": 0,
           "id": 594897, "release_site": "人人影视YYeTs",
           "lang": {"langlist": {"langdou": true, "langkor": true}, "desc": "韩  双语"}},
          {"native_name": "x", "id": 594867, "subtype": "Subrip(srt)", "lang": {"desc": "双语"}}
        ]}})json").object();
    const OnlineSubtitleSearchPage assrt = parseAssrtSearch(assrtBody, 2);
    QVERIFY(assrt.error.isEmpty());
    QCOMPARE(assrt.results.size(), 2);
    QCOMPARE(assrt.results[0].provider, 1);
    QCOMPARE(assrt.results[0].id, QStringLiteral("594897"));
    QCOMPARE(assrt.results[0].title,
             QString::fromUtf8("老大哥（美版） 第17季第26集/Big Brother US S17E26"));
    QCOMPARE(assrt.results[0].comments,
             QStringLiteral("big.brother.us.s17e26.720p.hdtv.x264-bajskorv"));
    QCOMPARE(assrt.results[0].subtitleFormat, QStringLiteral("VobSub"));
    QCOMPARE(assrt.results[0].language, QString::fromUtf8("韩 双语"));
    QVERIFY(assrt.results[0].files.isEmpty()); // files come from /sub/detail
    QVERIFY(assrt.hasMore);                     // a full page
    QVERIFY(!parseAssrtSearch(assrtBody, 15).hasMore);
    // Non-zero status is an API error (documented codes get a message).
    const OnlineSubtitleSearchPage assrtQuota = parseAssrtSearch(
        QJsonObject{{QStringLiteral("status"), 30900}}, 15);
    QCOMPARE(assrtQuota.error, QStringLiteral("ASSRT request quota exceeded"));
    QCOMPARE(parseAssrtSearch(QJsonObject{{QStringLiteral("status"), 101}}, 15).error,
             QStringLiteral("keyword must be longer than 3 characters"));
    QCOMPARE(parseAssrtSearch(QJsonObject{{QStringLiteral("status"), 20001}}, 15).error,
             QStringLiteral("invalid ASSRT token"));

    // GET /v1/sub/detail: filelist entries become individual files.
    const QJsonObject detailBody = QJsonDocument::fromJson(R"json({
      "status": 0, "sub": {"result": "succeed", "action": "detail", "subs": [{
        "filename": "movie.rar", "native_name": "洛东江大决战", "id": 602333,
        "down_count": 14, "url": "http://file0.assrt.net/download/602333/movie.rar?_=1&api=1",
        "size": 20180, "subtype": "VobSub", "title": "洛东江大决战 / Commando",
        "filelist": [
          {"url": "http://file0.assrt.net/onthefly/602333/-/1/a.srt?_=1", "f": "a.srt", "s": "52KB"},
          {"url": "http://file0.assrt.net/onthefly/602333/-/2/b.ass?_=1", "f": "b.ass", "s": "60KB"}
        ],
        "lang": {"desc": "双语", "langlist": {"langdou": true}}}]}})json").object();
    QString error;
    const OnlineSubtitleResult detail =
        parseAssrtDetail(detailBody, assrt.results[0], &error);
    QVERIFY2(error.isEmpty(), qPrintable(error));
    QCOMPARE(detail.id, QStringLiteral("602333"));
    QCOMPARE(detail.title, QString::fromUtf8("洛东江大决战"));
    QCOMPARE(detail.downloadCount, 14);
    QCOMPARE(detail.files.size(), 2);
    QCOMPARE(detail.files[0].id, QStringLiteral("0"));
    QCOMPARE(detail.files[0].fileName, QStringLiteral("a.srt"));
    QCOMPARE(detail.files[0].url,
             QStringLiteral("http://file0.assrt.net/onthefly/602333/-/1/a.srt?_=1"));
    QCOMPARE(detail.files[1].fileName, QStringLiteral("b.ass"));
    // Without a filelist the archive url is the only file.
    const QJsonObject single = QJsonDocument::fromJson(R"json({
      "status": 0, "sub": {"subs": [{"id": 1, "filename": "one.srt",
        "url": "http://file0.assrt.net/download/1/one.srt?_=1"}]}})json").object();
    const OnlineSubtitleResult singleDetail =
        parseAssrtDetail(single, assrt.results[1], &error);
    QVERIFY(error.isEmpty());
    QCOMPARE(singleDetail.files.size(), 1);
    QCOMPARE(singleDetail.files[0].fileName, QStringLiteral("one.srt"));
    QCOMPARE(singleDetail.title, QStringLiteral("x")); // kept from the search row
    parseAssrtDetail(QJsonObject{{QStringLiteral("status"), 0},
                                 {QStringLiteral("sub"), QJsonObject{}}},
                     assrt.results[1], &error);
    QCOMPARE(error, QStringLiteral("ASSRT detail has no subtitle data"));

    // --- helpers ------------------------------------------------------------
    QCOMPARE(openSubtitlesLanguageCode(0), QStringLiteral("zh-CN"));
    QCOMPARE(openSubtitlesLanguageCode(1), QStringLiteral("zh-TW"));
    QCOMPARE(openSubtitlesLanguageCode(2), QStringLiteral("en"));
    QCOMPARE(openSubtitlesLanguageCode(3), QStringLiteral("ja"));
    QCOMPARE(openSubtitlesLanguageCode(4), QStringLiteral("ko"));
    QCOMPARE(openSubtitlesLanguageCode(99), QStringLiteral("en"));
    QCOMPARE(subtitleSearchKeyword(QJsonObject{
                 {QStringLiteral("Type"), QStringLiteral("Episode")},
                 {QStringLiteral("Name"), QStringLiteral("Pilot")},
                 {QStringLiteral("SeriesName"), QStringLiteral("Show")},
                 {QStringLiteral("ParentIndexNumber"), 1},
                 {QStringLiteral("IndexNumber"), 2}}),
             QStringLiteral("Show S01E02"));
    QCOMPARE(subtitleSearchKeyword(QJsonObject{
                 {QStringLiteral("Type"), QStringLiteral("Movie")},
                 {QStringLiteral("Name"), QStringLiteral(" Movie ")}}),
             QStringLiteral("Movie"));
    QVERIFY(isArchiveFileName(QStringLiteral("x.RAR")));
    QVERIFY(isArchiveFileName(QStringLiteral("x.zip")));
    QVERIFY(!isArchiveFileName(QStringLiteral("x.srt")));
    QCOMPARE(subtitleLocalFileName(
                 QStringLiteral("dir/sub%20dir\\a:b.srt?_=1&api=1"),
                 QStringLiteral("fallback.srt")),
             QStringLiteral("a_b.srt"));
    QCOMPARE(subtitleLocalFileName(QStringLiteral("?x=1"), QStringLiteral("f.srt")),
             QStringLiteral("f.srt"));
    // Result round trip through the QML-facing QVariantMap.
    const OnlineSubtitleResult back =
        OnlineSubtitleResult::fromVariant(detail.toVariant());
    QCOMPARE(back.id, detail.id);
    QCOMPARE(back.files.size(), 2);
    QCOMPARE(back.files[1].url, detail.files[1].url);
}


void PlaybackContractTest::danmakuXmlRoundTripsAndParses() {
    const QByteArray xml = QByteArray(
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        "<i>\n"
        "  <chatserver>chat.dandanplay.net</chatserver>\n"
        "  <d p=\"12.34,1,25,16711680\" m=\"hello\">hello</d>\n"
        "  <d p=\"20.00,5,30,255\" m=\"top\"/>\n"
        "  <d p=\"30.00,4,25,0\" m=\"bottom\"/>\n"
        "</i>\n");
    QString error;
    const QVector<DanmakuComment> comments = parseDanmakuXml(xml, &error);
    QVERIFY(error.isEmpty());
    QCOMPARE(comments.size(), 3);
    QCOMPARE(comments[0].time, 12.34);
    QCOMPARE(comments[0].mode, 1);
    QCOMPARE(comments[0].size, 25);
    QCOMPARE(comments[0].color, 0xFF0000);
    QCOMPARE(comments[0].text, QStringLiteral("hello"));
    QCOMPARE(comments[1].mode, 5);
    QCOMPARE(comments[2].mode, 4);
    QCOMPARE(comments[2].color, 0);

    // Round trip: export the comments and read them back.
    const QByteArray exported = buildDanmakuXml(comments);
    QString error2;
    const QVector<DanmakuComment> back = parseDanmakuXml(exported, &error2);
    QVERIFY(error2.isEmpty());
    QCOMPARE(back.size(), comments.size());
    QCOMPARE(back[0].text, comments[0].text);
    QCOMPARE(back[0].time, comments[0].time);
    QCOMPARE(back[0].mode, comments[0].mode);
    QCOMPARE(back[0].color, comments[0].color);
    QCOMPARE(back[2].mode, comments[2].mode);

    // Text with XML special characters survives the round trip.
    QVector<DanmakuComment> tricky;
    DanmakuComment comment;
    comment.time = 1.5;
    comment.text = QStringLiteral("a < b & \"c\"");
    tricky.append(comment);
    const QVector<DanmakuComment> trickyBack =
        parseDanmakuXml(buildDanmakuXml(tricky), &error2);
    QCOMPARE(trickyBack.size(), 1);
    QCOMPARE(trickyBack[0].text, comment.text);

    // Broken XML is reported instead of silently producing garbage.
    QString error3;
    parseDanmakuXml(QByteArray("<i><d p=\"1,1,25,0\" m=\"x\""), &error3);
    QVERIFY(!error3.isEmpty());

    // Duplicates within half a second collapse into one comment.
    QVector<DanmakuComment> duplicates;
    for (int i = 0; i < 3; ++i) {
        DanmakuComment duplicate;
        duplicate.time = 10.0 + i * 0.2;
        duplicate.text = QStringLiteral("same");
        duplicates.append(duplicate);
    }
    DanmakuComment other;
    other.time = 12.0;
    other.text = QStringLiteral("same");
    duplicates.append(other);
    const QVector<DanmakuComment> merged = mergeDuplicateComments(duplicates);
    QCOMPARE(merged.size(), 2);
    QCOMPARE(merged[0].count, 3);
    QCOMPARE(merged[1].count, 1);
    QCOMPARE(merged[0].time, 10.0);

    // Export file name follows the reference pattern.
    QCOMPARE(danmakuExportFileName(QStringLiteral("Show: S01E02"),
                                   QDateTime(QDate(2024, 5, 6), QTime(7, 8, 9))),
             QStringLiteral("Hills_Danmaku_Show_S01E02_20240506-070809.xml"));
    QCOMPARE(sanitizeDanmakuFileName(QStringLiteral("a/b:c*d")),
             QStringLiteral("a_b_c_d"));
}

void PlaybackContractTest::danmakuApiParsersFollowDandanplayFormat() {
    // The comment list: p = "time,mode,color,userId".
    const QByteArray comments = QByteArray(R"json(
{"count":2,"comments":[
 {"cid":11,"p":"1.50,1,16777215,user","m":"first"},
 {"cid":12,"p":"2.00,5,255,user","m":"top"}]})json");
    QString error;
    const QVector<DanmakuComment> parsed =
        parseDandanplayComments(comments, &error);
    QVERIFY(error.isEmpty());
    QCOMPARE(parsed.size(), 2);
    QCOMPARE(parsed[0].id, 11);
    QCOMPARE(parsed[0].time, 1.5);
    QCOMPARE(parsed[0].mode, 1);
    QCOMPARE(parsed[0].color, 0xFFFFFF);
    QCOMPARE(parsed[0].text, QStringLiteral("first"));
    QCOMPARE(parsed[1].mode, 5);
    QCOMPARE(parsed[1].color, 0x0000FF);

    // A failed call reports the server side message.
    const QByteArray failed =
        QByteArray(R"json({"success":false,"errorCode":1,"errorMessage":"boom"})json");
    QString error2;
    parseDandanplayComments(failed, &error2);
    QCOMPARE(error2, QStringLiteral("boom"));

    // Search results.
    const QByteArray search = QByteArray(R"json(
{"success":true,"animes":[
 {"animeId":7,"animeTitle":"Frieren","typeDescription":"TV series","episodeCount":28,
  "imageUrl":"http://img","danmuUrl":{"name":"dandan","url":"http://d"}}]})json");
    QString error3;
    const QList<DanmakuAnime> animes = parseDandanplaySearch(search, &error3);
    QVERIFY(error3.isEmpty());
    QCOMPARE(animes.size(), 1);
    QCOMPARE(animes[0].animeId, 7);
    QCOMPARE(animes[0].animeTitle, QStringLiteral("Frieren"));
    QCOMPARE(animes[0].episodeCount, 28);
    QCOMPARE(animes[0].danmuName, QStringLiteral("dandan"));

    // Series details.
    const QByteArray bangumi = QByteArray(R"json(
{"success":true,"bangumi":{"animeTitle":"Frieren","episodes":[
 {"episodeId":100,"episodeTitle":"ep one","episodeNumber":"1"},
 {"episodeId":101,"episodeTitle":"ep two","episodeNumber":"2"}]}})json");
    QString error4;
    const QList<DanmakuEpisode> episodes =
        parseDandanplayBangumi(bangumi, &error4);
    QVERIFY(error4.isEmpty());
    QCOMPARE(episodes.size(), 2);
    QCOMPARE(episodes[0].episodeId, 100);
    QCOMPARE(episodes[1].episodeTitle, QStringLiteral("ep two"));

    // File match.
    const QByteArray match = QByteArray(R"json(
{"success":true,"isMatched":true,"matches":[
 {"animeId":7,"animeTitle":"Frieren","episodeId":100,"episodeTitle":"ep one",
  "shift":-1.5,"typeDescription":"TV series"}]})json");
    QString error5;
    const QList<DanmakuMatch> matches = parseDandanplayMatch(match, &error5);
    QVERIFY(error5.isEmpty());
    QCOMPARE(matches.size(), 1);
    QCOMPARE(matches[0].episodeId, 100);
    QCOMPARE(matches[0].shift, -1.5);

    // Signature: base64(sha256(appId + timestamp + path + appSecret)).
    QCOMPARE(dandanplaySignature(QStringLiteral("id"), 1700000000,
                                  QStringLiteral("/api/v2/search/anime"),
                                  QStringLiteral("secret")),
             QStringLiteral("ujNjnO9xoRh0l/NixOb3GhTDYxIiJICdFPdpBFMixP4="));

    // The keyword / file name helpers.
    QCOMPARE(danmakuSearchKeyword(QJsonObject{
                 {QStringLiteral("Type"), QStringLiteral("Episode")},
                 {QStringLiteral("Name"), QStringLiteral("Pilot")},
                 {QStringLiteral("SeriesName"), QStringLiteral("Show")}}),
             QStringLiteral("Show"));
    QCOMPARE(danmakuSearchKeyword(QJsonObject{
                 {QStringLiteral("Name"), QStringLiteral(" Movie ")}}),
             QStringLiteral("Movie"));
    QCOMPARE(danmakuFileName(QJsonObject{
                 {QStringLiteral("Path"), QStringLiteral("/tv/Show/ep01.mkv")}}),
             QStringLiteral("ep01.mkv"));
    QCOMPARE(danmakuFileName(QJsonObject{
                 {QStringLiteral("Name"), QStringLiteral("Fallback")}}),
             QStringLiteral("Fallback"));
}

void PlaybackContractTest::danmakuSettingsClampAndPersist() {
    DanmakuSettings settings;
    settings.opacity = 5.0;
    settings.scale = 0.0;
    settings.scrollSpeed = 9.0;
    settings.maxScrollLines = 100;
    settings.maxOnScreen = 0;
    settings.syncOffsetMs = 999999;
    settings.chConvert = 7;
    settings.apiUrl = QStringLiteral("https://example.com/");
    settings.clamp();
    QCOMPARE(settings.opacity, 1.0);
    QCOMPARE(settings.scale, 0.1);
    QCOMPARE(settings.scrollSpeed, 3.0);
    QCOMPARE(settings.maxScrollLines, 20);
    QCOMPARE(settings.maxOnScreen, 1);
    QCOMPARE(settings.syncOffsetMs, 36000);
    QCOMPARE(settings.chConvert, 2);
    QCOMPARE(settings.apiUrl, QStringLiteral("https://example.com"));

    // Round trip through the QML facing map.
    const DanmakuSettings back = DanmakuSettings::fromMap(settings.toMap());
    QCOMPARE(back.opacity, settings.opacity);
    QCOMPARE(back.scale, settings.scale);
    QCOMPARE(back.scrollSpeed, settings.scrollSpeed);
    QCOMPARE(back.maxScrollLines, settings.maxScrollLines);
    QCOMPARE(back.maxTopLines, settings.maxTopLines);
    QCOMPARE(back.maxBottomLines, settings.maxBottomLines);
    QCOMPARE(back.maxOnScreen, settings.maxOnScreen);
    QCOMPARE(back.syncOffsetMs, settings.syncOffsetMs);
    QCOMPARE(back.bold, settings.bold);
    QCOMPARE(back.mergeDuplicates, settings.mergeDuplicates);
    QCOMPARE(back.chConvert, settings.chConvert);
    QCOMPARE(back.apiUrl, settings.apiUrl);
    QCOMPARE(back.appId, settings.appId);
    QCOMPARE(back.appSecret, settings.appSecret);
}

void PlaybackContractTest::renderPolicyDetectsDynamicRangeAndMapsToMpvOptions() {
    const auto videoStream = [](const QString& range, const QString& type,
                                const QString& profile) {
        return QJsonObject{
            {QStringLiteral("Type"), QStringLiteral("Video")},
            {QStringLiteral("VideoRange"), range},
            {QStringLiteral("VideoType"), type},
            {QStringLiteral("Profile"), profile},
        };
    };
    const auto source = [](const QJsonObject& stream) {
        return QJsonObject{
            {QStringLiteral("Id"), QStringLiteral("source")},
            {QStringLiteral("MediaStreams"), QJsonArray{stream}},
        };
    };

    // --- detection ----------------------------------------------------------
    QCOMPARE(detectDisplayKind(source(videoStream(QStringLiteral("DV"),
                                                  QStringLiteral("DolbyVision"),
                                                  QStringLiteral("dvhe.05.06")))),
             VideoDisplayKind::DolbyVision);
    QCOMPARE(detectDisplayKind(source(videoStream(QStringLiteral("HDR10"),
                                                  QStringLiteral("HDR10"),
                                                  QStringLiteral("Main 10")))),
             VideoDisplayKind::Hdr);
    QCOMPARE(detectDisplayKind(source(videoStream(QStringLiteral("SDR"),
                                                  QStringLiteral("SDR"),
                                                  QStringLiteral("High")))),
             VideoDisplayKind::Sdr);
    // A DoVi stream that only announces itself through its DvProfile.
    QCOMPARE(detectDisplayKind(source(QJsonObject{
                  {QStringLiteral("Type"), QStringLiteral("Video")},
                  {QStringLiteral("Profile"), QStringLiteral("Main 10")},
                  {QStringLiteral("DvProfile"), QStringLiteral("dvh1.05.06")},
              })),
             VideoDisplayKind::DolbyVision);
    // Real Emby servers report VideoRange="DolbyVision" plus ExtendedVideo*;
    // the old detector only accepted "DV" / dv* profiles and returned Unknown.
    QCOMPARE(detectDisplayKind(source(QJsonObject{
                  {QStringLiteral("Type"), QStringLiteral("Video")},
                  {QStringLiteral("VideoRange"), QStringLiteral("DolbyVision")},
                  {QStringLiteral("ExtendedVideoType"),
                   QStringLiteral("DolbyVision")},
                  {QStringLiteral("ExtendedVideoSubType"),
                   QStringLiteral("DoviProfile81")},
              })),
             VideoDisplayKind::DolbyVision);
    QCOMPARE(detectDisplayKind(QJsonObject{}), VideoDisplayKind::Unknown);
    QCOMPARE(displayKindLabel(VideoDisplayKind::DolbyVision),
             QStringLiteral("Dolby Vision"));

    // --- defaults -----------------------------------------------------------
    RenderPreferences preferences;
    QCOMPARE(preferences.priority, DisplayPriority::Auto);
    QCOMPARE(preferences.passthrough, HdrPassthrough::Auto);
    QVERIFY(preferences.doviSoftwareDecode);

    const QVector<MpvOption> adaptive = buildRenderMpvOptions(
        preferences, VideoDisplayKind::Hdr);
    QCOMPARE(lastOptionValue(adaptive, QStringLiteral("target-prim")).toString(),
             QStringLiteral("auto"));
    QCOMPARE(lastOptionValue(adaptive, QStringLiteral("target-trc")).toString(),
             QStringLiteral("auto"));
    QCOMPARE(lastOptionValue(adaptive, QStringLiteral("target-colorspace-hint"))
                 .toString(),
             QStringLiteral("auto"));
    // No Dolby Vision content, so the decoder is left alone.
    QCOMPARE(optionCount(adaptive, QStringLiteral("hwdec")), 0);

    // --- Dolby Vision: only a stream with no HDR10 base layer is forced to
    //     software decoding; HDR10-compatible DV keeps hardware decoding ---
    const QJsonObject pureDovi = source(videoStream(
        QStringLiteral("DolbyVision"), QString(),
        QStringLiteral("dvhe.05.06")));
    const QJsonObject compatibleDovi = source(QJsonObject{
        {QStringLiteral("Type"), QStringLiteral("Video")},
        {QStringLiteral("VideoRange"), QStringLiteral("DolbyVision")},
        {QStringLiteral("Profile"), QStringLiteral("Main 10")},
        {QStringLiteral("ExtendedVideoType"), QStringLiteral("DolbyVision")},
        {QStringLiteral("ExtendedVideoSubType"), QStringLiteral("DoviProfile81")},
        {QStringLiteral("ExtendedVideoSubTypeDescription"),
         QStringLiteral("Profile 8.1 (HDR10 compatible)")},
    });
    QCOMPARE(detectDisplayKind(pureDovi), VideoDisplayKind::DolbyVision);
    QCOMPARE(detectDisplayKind(compatibleDovi), VideoDisplayKind::DolbyVision);
    QVERIFY(isPureDolbyVision(pureDovi));
    QVERIFY(!isPureDolbyVision(compatibleDovi));
    QVERIFY(!isPureDolbyVision(QJsonObject{}));

    const QVector<MpvOption> dovi = buildRenderMpvOptions(
        preferences, VideoDisplayKind::DolbyVision, pureDovi);
    QCOMPARE(lastOptionValue(dovi, QStringLiteral("hwdec")).toString(),
             QStringLiteral("no"));
    QCOMPARE(optionCount(buildRenderMpvOptions(
                             preferences, VideoDisplayKind::DolbyVision,
                             compatibleDovi),
                         QStringLiteral("hwdec")),
             0);

    RenderPreferences noSoftware = preferences;
    noSoftware.doviSoftwareDecode = false;
    const QVector<MpvOption> doviKept = buildRenderMpvOptions(
        noSoftware, VideoDisplayKind::DolbyVision, pureDovi);
    QCOMPARE(optionCount(doviKept, QStringLiteral("hwdec")), 0);

    // --- priority -----------------------------------------------------------
    RenderPreferences sdr;
    sdr.priority = DisplayPriority::Sdr;
    const QVector<MpvOption> toSdr =
        buildRenderMpvOptions(sdr, VideoDisplayKind::Hdr);
    QCOMPARE(lastOptionValue(toSdr, QStringLiteral("target-prim")).toString(),
             QStringLiteral("bt.709"));
    QCOMPARE(lastOptionValue(toSdr, QStringLiteral("target-trc")).toString(),
             QStringLiteral("gamma2.2"));

    RenderPreferences hdr;
    hdr.priority = DisplayPriority::Hdr;
    const QVector<MpvOption> toHdr =
        buildRenderMpvOptions(hdr, VideoDisplayKind::Hdr);
    QCOMPARE(lastOptionValue(toHdr, QStringLiteral("target-prim")).toString(),
             QStringLiteral("bt.2020"));
    QCOMPARE(lastOptionValue(toHdr, QStringLiteral("target-trc")).toString(),
             QStringLiteral("pq"));

    RenderPreferences doviFirst;
    doviFirst.priority = DisplayPriority::DolbyVision;
    const QVector<MpvOption> doviToHdr =
        buildRenderMpvOptions(doviFirst, VideoDisplayKind::DolbyVision);
    QCOMPARE(lastOptionValue(doviToHdr, QStringLiteral("target-trc")).toString(),
             QStringLiteral("pq"));
    // SDR content is not pushed into a PQ curve.
    const QVector<MpvOption> doviToSdr =
        buildRenderMpvOptions(doviFirst, VideoDisplayKind::Sdr);
    QCOMPARE(lastOptionValue(doviToSdr, QStringLiteral("target-trc")).toString(),
             QStringLiteral("gamma2.2"));

    // --- passthrough --------------------------------------------------------
    RenderPreferences passthrough;
    passthrough.passthrough = HdrPassthrough::On;
    QCOMPARE(lastOptionValue(buildRenderMpvOptions(passthrough,
                                                    VideoDisplayKind::Hdr),
                              QStringLiteral("target-colorspace-hint"))
                 .toString(),
             QStringLiteral("yes"));
    passthrough.passthrough = HdrPassthrough::Off;
    QCOMPARE(lastOptionValue(buildRenderMpvOptions(passthrough,
                                                    VideoDisplayKind::Hdr),
                              QStringLiteral("target-colorspace-hint"))
                 .toString(),
             QStringLiteral("no"));

    // --- the option contract parses the shell's keys ------------------------
    const RenderPreferences parsed = RenderPreferences::fromOptions(QJsonObject{
        {QStringLiteral("displayPriority"), QStringLiteral("dovi")},
        {QStringLiteral("hdrPassthrough"), QStringLiteral("on")},
        {QStringLiteral("doviSoftwareDecode"), false},
    });
    QCOMPARE(parsed.priority, DisplayPriority::DolbyVision);
    QCOMPARE(parsed.passthrough, HdrPassthrough::On);
    QVERIFY(!parsed.doviSoftwareDecode);

    // --- legacy render API: the pure-DV override wins over hwdec ----------
    const QJsonObject pureDvSource =
        source(videoStream(QStringLiteral("DV"), QStringLiteral("DolbyVision"),
                           QStringLiteral("dvhe.05.06")));
    const QVector<MpvOption> mapped = buildPlaybackMpvOptions(
        QJsonObject{{QStringLiteral("hardwareDecode"),
                     QStringLiteral("auto-safe")},
                    {QStringLiteral("rendererPreset"),
                     QStringLiteral("compatibility")}},
        pureDvSource);
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("hwdec")).toString(),
             QStringLiteral("no"));
    // gpu-next reshapes Dolby Vision itself, hardware-decoded too.
    const QJsonObject nativeOptions{
        {QStringLiteral("hardwareDecode"), QStringLiteral("auto-safe")}};
    QCOMPARE(lastOptionValue(buildPlaybackMpvOptions(nativeOptions,
                                                     pureDvSource),
                             QStringLiteral("hwdec")).toString(),
             QStringLiteral("auto-safe"));
    QVERIFY(!renderPreferencesFor(nativeOptions).doviSoftwareDecode);
    // An SDR item keeps the user's hardware decoder setting.
    const QVector<MpvOption> mappedSdr = buildPlaybackMpvOptions(
        QJsonObject{{QStringLiteral("hardwareDecode"),
                     QStringLiteral("auto-safe")}},
        source(videoStream(QStringLiteral("SDR"), QStringLiteral("SDR"),
                           QStringLiteral("High"))));
    QCOMPARE(lastOptionValue(mappedSdr, QStringLiteral("hwdec")).toString(),
             QStringLiteral("auto-safe"));
    // The common WEB-DL DV case (Profile 8.1, HDR10-compatible) must not be
    // pushed to software decoding just because it carries Dolby Vision.
    const QVector<MpvOption> mappedCompatible = buildPlaybackMpvOptions(
        QJsonObject{{QStringLiteral("hardwareDecode"),
                     QStringLiteral("auto-safe")}},
        compatibleDovi);
    QCOMPARE(lastOptionValue(mappedCompatible, QStringLiteral("hwdec"))
                 .toString(),
             QStringLiteral("auto-safe"));
}

void PlaybackContractTest::errorEventLineUsesTheHillsPrefixAndCompactJson() {
    PlaybackError error;
    error.stage = QStringLiteral("load");
    error.code = QStringLiteral("load_timeout");
    error.message = QStringLiteral("加载超时");
    const QByteArray line = playbackErrorEventLine(error);

    QVERIFY(line.startsWith("HILLS_MPV_EVENT:"));
    QVERIFY(line.endsWith('\n'));
    QCOMPARE(line.count('\n'), 1); // compact JSON, no embedded newlines
    const QJsonObject decoded = decodeTrackEvent(line);
    QCOMPARE(decoded.value(QStringLiteral("event")).toString(),
             QStringLiteral("playback-error"));
    QCOMPARE(decoded.value(QStringLiteral("stage")).toString(),
             QStringLiteral("load"));
    QCOMPARE(decoded.value(QStringLiteral("code")).toString(),
             QStringLiteral("load_timeout"));
    QCOMPARE(decoded.value(QStringLiteral("message")).toString(),
             QStringLiteral("加载超时"));
}

void PlaybackContractTest::errorEventLineRedactsApiKeyAndToken() {
    PlaybackError error;
    error.stage = QStringLiteral("end-file");
    error.code = QStringLiteral("end_file_error");
    error.url = QStringLiteral(
        "https://emby.test/Videos/abc/stream.mkv?Static=true&api_key=SECRET"
        "&X-Emby-Token=HIDDEN&DeviceId=abcdefgh&PlaySessionId=ps-123456");
    const QJsonObject decoded =
        decodeTrackEvent(playbackErrorEventLine(error));
    const QString url = decoded.value(QStringLiteral("url")).toString();

    QVERIFY(!url.contains(QStringLiteral("SECRET")));
    QVERIFY(!url.contains(QStringLiteral("HIDDEN")));
    QVERIFY(url.contains(QStringLiteral("api_key=***")));
    QVERIFY(url.contains(QStringLiteral("X-Emby-Token=***")));
    QVERIFY(url.contains(QStringLiteral("DeviceId=abcd...")));
    QVERIFY(url.contains(QStringLiteral("PlaySessionId=ps-1...")));
    // The URL summary built from the same value must not leak either.
    QVERIFY(!QJsonDocument(decoded).toJson(QJsonDocument::Compact)
                 .contains("SECRET"));
}

void PlaybackContractTest::urlSummarySplitsHostPathAndNonSecretQuery() {
    const QJsonObject summary = urlSummary(QStringLiteral(
        "https://emby.test:8096/Videos/abc/stream.mkv"
        "?Static=true&MediaSourceId=src&api_key=***"));
    QCOMPARE(summary.value(QStringLiteral("url_host")).toString(),
             QStringLiteral("emby.test"));
    QCOMPARE(summary.value(QStringLiteral("url_path")).toString(),
             QStringLiteral("/Videos/abc/stream.mkv"));
    QCOMPARE(summary.value(QStringLiteral("static")).toBool(), true);
    const QJsonArray keys =
        summary.value(QStringLiteral("url_query_keys")).toArray();
    QVERIFY(keys.contains(QStringLiteral("Static")));
    QVERIFY(keys.contains(QStringLiteral("MediaSourceId")));
    QVERIFY(keys.contains(QStringLiteral("api_key")));
}

void PlaybackContractTest::errorEventLineCarriesDiagnostics() {
    PlaybackError error;
    error.stage = QStringLiteral("load");
    error.code = QStringLiteral("load_started");
    error.attempt = 2;
    error.maxAttempts = 5;
    error.elapsedMs = 15012;
    error.displayKind = QStringLiteral("Dolby Vision");
    error.doviSoftwareDecode = true;
    error.hwdec = QStringLiteral("no");
    error.video = QJsonObject{
        {QStringLiteral("Codec"), QStringLiteral("hevc")},
    };
    const QJsonObject decoded =
        decodeTrackEvent(playbackErrorEventLine(error));

    QCOMPARE(decoded.value(QStringLiteral("attempt")).toInt(), 2);
    QCOMPARE(decoded.value(QStringLiteral("max_attempts")).toInt(), 5);
    QCOMPARE(decoded.value(QStringLiteral("elapsed_ms")).toDouble(), 15012.0);
    QCOMPARE(decoded.value(QStringLiteral("display_kind")).toString(),
             QStringLiteral("Dolby Vision"));
    QCOMPARE(decoded.value(QStringLiteral("dovi_software_decode")).toBool(),
             true);
    QCOMPARE(decoded.value(QStringLiteral("hwdec")).toString(),
             QStringLiteral("no"));
    QCOMPARE(decoded.value(QStringLiteral("video"))
                 .toObject()
                 .value(QStringLiteral("Codec"))
                 .toString(),
             QStringLiteral("hevc"));
}

void PlaybackContractTest::videoDiagnosticsReportsWhichFieldsArePresent() {
    QJsonArray streams;
    streams.append(QJsonObject{
        {QStringLiteral("Type"), QStringLiteral("Video")},
        {QStringLiteral("Codec"), QStringLiteral("hevc")},
        {QStringLiteral("VideoRange"), QStringLiteral("HDR")},
    });
    QJsonObject source;
    source.insert(QStringLiteral("MediaStreams"), streams);

    const QJsonObject diagnostics = videoDiagnostics(source);
    const QJsonArray present =
        diagnostics.value(QStringLiteral("fields_present")).toArray();
    QVERIFY(present.contains(QStringLiteral("Codec")));
    QVERIFY(present.contains(QStringLiteral("VideoRange")));
    QCOMPARE(diagnostics.value(QStringLiteral("VideoRange")).toString(),
             QStringLiteral("HDR"));
    // An absent field now means the server did not report it: MediaStream
    // round-trips DvProfile / ExtendedVideo* / colour metadata into the
    // payload. The diagnostic must make the absence explicit.
    QVERIFY(!present.contains(QStringLiteral("DvProfile")));

    const QJsonObject rich = videoDiagnostics(QJsonObject{
        {QStringLiteral("MediaStreams"), QJsonArray{QJsonObject{
             {QStringLiteral("Type"), QStringLiteral("Video")},
             {QStringLiteral("VideoRange"), QStringLiteral("DolbyVision")},
             {QStringLiteral("DvProfile"), QStringLiteral("dvh1.05.06")},
             {QStringLiteral("PixelFormat"), QStringLiteral("yuv420p10le")},
             {QStringLiteral("ExtendedVideoSubType"),
              QStringLiteral("DoviProfile81")},
             {QStringLiteral("ExtendedVideoSubTypeDescription"),
              QStringLiteral("Profile 8.1 (HDR10 compatible)")},
         }}}});
    const QJsonArray richPresent =
        rich.value(QStringLiteral("fields_present")).toArray();
    QVERIFY(richPresent.contains(QStringLiteral("DvProfile")));
    QVERIFY(richPresent.contains(QStringLiteral("PixelFormat")));
    QVERIFY(richPresent.contains(QStringLiteral("ExtendedVideoSubType")));
    QVERIFY(richPresent.contains(
        QStringLiteral("ExtendedVideoSubTypeDescription")));
}

void PlaybackContractTest::ordinaryItemUsesDirectStreamUrlVerbatim() {
    // The reference player and every other client play this exact URL
    // (/videos/{id}/original.mp4 with the server's own query parameters).
    // Rewriting it to /emby/... or to /Videos/{id}/stream.{container} with
    // Static=true was tried and proved irrelevant to playback, so the
    // server-supplied direct URL is used verbatim.
    EmbyStream stream(QStringLiteral("https://media.example"),
                      QStringLiteral("token"), QStringLiteral("device"));
    QJsonObject source{
        {QStringLiteral("Id"), QStringLiteral("source")},
        {QStringLiteral("Container"), QStringLiteral("mp4")},
        {QStringLiteral("Path"), QStringLiteral("/media/movie.mp4")},
        {QStringLiteral("SupportsDirectPlay"), true},
        {QStringLiteral("DirectStreamUrl"),
         QStringLiteral("/videos/68285/original.mp4?api_key=abc")},
    };
    const QUrl url(stream.buildPlaybackUrl(QStringLiteral("68285"), source,
                                           nullptr));
    QCOMPARE(url.host(), QStringLiteral("media.example"));
    QCOMPARE(url.path(), QStringLiteral("/videos/68285/original.mp4"));
    QVERIFY(!url.path().startsWith(QStringLiteral("/emby")));
    const QUrlQuery query(url);
    QVERIFY(!query.hasQueryItem(QStringLiteral("Static")));
    QVERIFY(!query.hasQueryItem(QStringLiteral("Tag")));

    // Still no transcoding when the server offers no direct source at all.
    source.remove(QStringLiteral("DirectStreamUrl"));
    source.insert(QStringLiteral("SupportsDirectPlay"), false);
    source.insert(QStringLiteral("SupportsDirectStream"), false);
    PlaybackUrlPolicy policy;
    policy.forceDirectPlay = true;
    const QUrl forced(stream.buildPlaybackUrl(QStringLiteral("68285"), source,
                                              nullptr, policy));
    QCOMPARE(forced.path(), QStringLiteral("/Videos/68285/stream.mp4"));
    QCOMPARE(QUrlQuery(forced).queryItemValue(QStringLiteral("Static")),
             QStringLiteral("true"));
}

void PlaybackContractTest::networkResilienceOptionsAreStructuredAndProtected() {
    QJsonObject custom{
        {QStringLiteral("network-timeout"), QStringLiteral("OVERRIDE")},
        {QStringLiteral("stream-lavf-o"), QStringLiteral("OVERRIDE")},
        {QStringLiteral("demuxer-lavf-o"), QStringLiteral("OVERRIDE")},
        {QStringLiteral("user-agent"), QStringLiteral("OVERRIDE")},
    };
    QJsonObject options;
    options.insert(QStringLiteral("extraMpvOptions"), custom);
    const QVector<MpvOption> built = buildPlaybackMpvOptions(options);

    QCOMPARE(lastOptionValue(built, QStringLiteral("network-timeout"))
                 .toString(),
             QStringLiteral("30"));
    // reconnect* is a stream/protocol option. The reference player's
    // demuxer-lavf-o made mpv log "Could not set AVOption reconnect='1'".
    QCOMPARE(lastOptionValue(built, QStringLiteral("stream-lavf-o"))
                 .toString(),
             QStringLiteral("reconnect=1,reconnect_streamed=1,"
                            "reconnect_on_network_error=1,"
                            "reconnect_delay_max=31"));
    QCOMPARE(
        lastOptionValue(built, QStringLiteral("user-agent")).toString(),
        QStringLiteral("sealPlayer/Windows"));
    for (const MpvOption& option : built) {
        QVERIFY(option.value.toString() != QStringLiteral("OVERRIDE"));
    }
    QVERIFY(isProtectedMpvOption(QStringLiteral("network-timeout")));
    QVERIFY(isProtectedMpvOption(QStringLiteral("stream-lavf-o")));
    QVERIFY(isProtectedMpvOption(QStringLiteral("demuxer-lavf-o")));
    QVERIFY(isProtectedMpvOption(QStringLiteral("user-agent")));
}

void PlaybackContractTest::streamBufferSizeCoversInterleavedReads() {
    // Fallback for sources without a split audio connection: large enough
    // for the ~12 MiB interleave gap measured on one 4K mp4, small enough
    // that a seek does not read through hundreds of MiB first.
    const QVector<MpvOption> built = buildPlaybackMpvOptions(QJsonObject{});
    QCOMPARE(lastOptionValue(built, QStringLiteral("stream-buffer-size"))
                 .toString(),
             QStringLiteral("16MiB"));
    QVERIFY(isProtectedMpvOption(QStringLiteral("stream-buffer-size")));

    QJsonObject custom;
    custom.insert(QStringLiteral("stream-buffer-size"),
                  QStringLiteral("128KiB"));
    QJsonObject options;
    options.insert(QStringLiteral("extraMpvOptions"), custom);
    QCOMPARE(lastOptionValue(buildPlaybackMpvOptions(options),
                             QStringLiteral("stream-buffer-size"))
                 .toString(),
             QStringLiteral("16MiB"));
}

void PlaybackContractTest::splitAudioConnectionOnlyForMp4Family() {
    auto source = [](const QString& container, QJsonArray streams) {
        QJsonObject s;
        s.insert(QStringLiteral("Container"), container);
        s.insert(QStringLiteral("MediaStreams"), streams);
        return s;
    };
    auto stream = [](const QString& type, bool external = false) {
        QJsonObject o;
        o.insert(QStringLiteral("Type"), type);
        o.insert(QStringLiteral("IsExternal"), external);
        return o;
    };
    const QJsonArray twoAudio{stream(QStringLiteral("Video")),
                              stream(QStringLiteral("Audio")),
                              stream(QStringLiteral("Audio")),
                              stream(QStringLiteral("Subtitle"))};
    QCOMPARE(splitAudioConnectionTrackCount(
                 source(QStringLiteral("mp4"), twoAudio)), 2);
    QCOMPARE(splitAudioConnectionTrackCount(
                 source(QStringLiteral("mov,mp4,m4a,3gp"), twoAudio)), 2);
    QCOMPARE(splitAudioConnectionTrackCount(
                 source(QStringLiteral("mkv"), twoAudio)), 0);
    QCOMPARE(splitAudioConnectionTrackCount(source(
                 QStringLiteral("mp4"),
                 QJsonArray{stream(QStringLiteral("Video"))})), 0);
    QCOMPARE(splitAudioConnectionTrackCount(source(
                 QStringLiteral("mp4"),
                 QJsonArray{stream(QStringLiteral("Audio")),
                            stream(QStringLiteral("Audio"), true)})), 0);
}

void PlaybackContractTest::stallTimeoutMessageNamesThePosition() {
    QCOMPARE(stallTimeoutMessage(61.58, 15, QStringLiteral("Dolby Vision")),
             QStringLiteral("播放中缓冲超时：在 01:01 处等待数据超过 15 秒"
                            "（Dolby Vision）；详情见诊断日志。"));
    QVERIFY(stallTimeoutMessage(3725, 15, QStringLiteral("HDR"))
                .contains(QStringLiteral("1:02:05")));
}

QTEST_APPLESS_MAIN(PlaybackContractTest)

#include "playback_contract_test.moc"

void PlaybackContractTest::mpvConfigIsIncludedOnlyWhenTheFileExists() {
    // Nothing to inject without a config path.
    QCOMPARE(mpvConfigIncludePath(QJsonObject()), QString());

    // A path that does not exist is ignored (the file may have been deleted).
    QJsonObject options;
    options["mpvConfig"] = "C:/sealPlayer/does-not-exist/mpv.conf";
    QCOMPARE(mpvConfigIncludePath(options), QString());

    // An existing file is injected as a whole.
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    const QString path = dir.filePath("mpv.conf");
    QFile file(path);
    QVERIFY(file.open(QIODevice::WriteOnly));
    file.write("volume=42\n");
    file.close();

    options["mpvConfig"] = path;
    QCOMPARE(mpvConfigIncludePath(options), path);
}

void PlaybackContractTest::diskCacheMapsToMpvOptions() {
    const QJsonObject options{
        {QStringLiteral("cacheMegabytes"), 150},
        {QStringLiteral("diskCacheEnabled"), true},
        {QStringLiteral("diskCacheMegabytes"), 2048},
        {QStringLiteral("diskCacheDirectory"),
         QStringLiteral("C:/cache/sealPlayer")},
    };
    const QVector<MpvOption> mapped = buildPlaybackMpvOptions(options);
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("cache-on-disk")).toString(),
             QStringLiteral("yes"));
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("demuxer-cache-dir"))
                 .toString(),
             QStringLiteral("C:/cache/sealPlayer"));
    // The cache file is held open while playing: it can only be removed when
    // the cache is destroyed.
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("demuxer-cache-unlink-files"))
                 .toString(),
             QStringLiteral("whendone"));
    // The disk cache replaces the in-memory one, so it carries the size.
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("demuxer-max-bytes"))
                 .toString(),
             QStringLiteral("2048MiB"));

    const QJsonObject off{
        {QStringLiteral("cacheMegabytes"), 150},
        {QStringLiteral("diskCacheEnabled"), false},
    };
    const QVector<MpvOption> withoutDisk = buildPlaybackMpvOptions(off);
    QCOMPARE(lastOptionValue(withoutDisk, QStringLiteral("cache-on-disk"))
                 .toString(),
             QStringLiteral("no"));
    QCOMPARE(lastOptionValue(withoutDisk, QStringLiteral("demuxer-max-bytes"))
                 .toString(),
             QStringLiteral("150MiB"));
}

void PlaybackContractTest::directLinkPolicyChoosesStrmAndLiveChannelUrls() {
    const EmbyStream stream(QStringLiteral("https://media.example"),
                            QStringLiteral("token"),
                            QStringLiteral("device"));

    const QJsonObject strmSource{
        {QStringLiteral("Id"), QStringLiteral("source")},
        {QStringLiteral("Container"), QStringLiteral("strm")},
        {QStringLiteral("Path"), QStringLiteral("/media/movie.strm")},
        {QStringLiteral("SupportsDirectPlay"), false},
        {QStringLiteral("SupportsDirectStream"), true},
        {QStringLiteral("DirectStreamUrl"),
         QStringLiteral("https://cdn.example/movie.mkv")},
    };
    QVERIFY(EmbyStream::isStrmSource(strmSource));

    // Off: the server proxies the file.
    QString method;
    const QString proxied = stream.buildPlaybackUrl(
        QStringLiteral("item"), strmSource, &method);
    QVERIFY(proxied.startsWith(
        QStringLiteral("https://media.example/Videos/item/stream?")));
    QVERIFY(!proxied.contains(QStringLiteral("cdn.example")));
    QCOMPARE(method, QStringLiteral("DirectStream"));

    // On: the direct URL of the strm file is followed.
    PlaybackUrlPolicy policy;
    policy.strmDirectLink = true;
    const QString direct = stream.buildPlaybackUrl(
        QStringLiteral("item"), strmSource, &method, policy);
    QCOMPARE(direct, QStringLiteral("https://cdn.example/movie.mkv"));

    // A live-TV channel without a direct link plays the server's stream file.
    const QJsonObject channelSource{
        {QStringLiteral("Id"), QStringLiteral("source")},
        {QStringLiteral("Container"), QStringLiteral("ts")},
        {QStringLiteral("SupportsDirectPlay"), false},
        {QStringLiteral("SupportsDirectStream"), true},
        {QStringLiteral("LiveStreamId"), QStringLiteral("live-1")},
    };
    PlaybackUrlPolicy channel;
    channel.liveChannel = true;
    const QString server = stream.buildPlaybackUrl(
        QStringLiteral("channel"), channelSource, &method, channel);
    QVERIFY(server.startsWith(QStringLiteral(
        "https://media.example/LiveTv/LiveStreamFiles/live-1/stream.ts?")));
    QVERIFY(server.contains(QStringLiteral("api_key=token")));

    // With the direct link enabled the channel's own URL wins.
    QJsonObject channelWithDirect = channelSource;
    channelWithDirect.insert(QStringLiteral("DirectStreamUrl"),
                             QStringLiteral("http://tuner.example/live.ts"));
    channel.tvChannelDirectLink = true;
    QCOMPARE(stream.buildPlaybackUrl(QStringLiteral("channel"),
                                      channelWithDirect, &method, channel),
             QStringLiteral("http://tuner.example/live.ts"));
}

void PlaybackContractTest::transcodingUrlIsNeverUsed() {
    const EmbyStream stream(QStringLiteral("https://media.example"),
                            QStringLiteral("token"),
                            QStringLiteral("device"));

    // No direct path, only a TranscodingUrl: an ordinary library item must
    // ignore transcoding and force a Static=true original-file URL.
    const QJsonObject transcodeOnly{
        {QStringLiteral("Id"), QStringLiteral("source")},
        {QStringLiteral("Container"), QStringLiteral("mkv")},
        {QStringLiteral("SupportsDirectPlay"), false},
        {QStringLiteral("SupportsDirectStream"), false},
        {QStringLiteral("TranscodingUrl"),
         QStringLiteral("/Videos/item/master.m3u8?api_key=token")},
    };
    PlaybackUrlPolicy policy;
    policy.forceDirectPlay = true;
    policy.playSessionId = QStringLiteral("session");
    policy.startSeconds = 12.0;
    QString method;
    const QString forced = stream.buildPlaybackUrl(
        QStringLiteral("item"), transcodeOnly, &method, policy);
    QVERIFY(forced.startsWith(QStringLiteral(
        "https://media.example/Videos/item/stream.mkv?")));
    QVERIFY(!forced.contains(QStringLiteral("master.m3u8")));
    QVERIFY(forced.contains(QStringLiteral("Static=true")));
    QVERIFY(!forced.contains(QStringLiteral("Static=false")));
    QVERIFY(forced.contains(QStringLiteral("PlaySessionId=session")));
    QVERIFY(forced.contains(QStringLiteral("StartTimeTicks=120000000")));
    QVERIFY(method != QStringLiteral("Transcode"));
    QCOMPARE(method, QStringLiteral("DirectPlay"));

    // Live TV (forceDirectPlay stays false): the TranscodingUrl is still
    // ignored, and the existing LiveTv URL branch is unchanged.
    QJsonObject liveSource = transcodeOnly;
    liveSource.insert(QStringLiteral("LiveStreamId"),
                      QStringLiteral("live-1"));
    PlaybackUrlPolicy live;
    live.liveChannel = true;
    const QString liveUrl = stream.buildPlaybackUrl(
        QStringLiteral("channel"), liveSource, &method, live);
    QVERIFY(!liveUrl.contains(QStringLiteral("master.m3u8")));
    QVERIFY(liveUrl.startsWith(QStringLiteral(
        "https://media.example/LiveTv/LiveStreamFiles/live-1/stream.mkv?")));
    QVERIFY(liveUrl.contains(QStringLiteral("api_key=token")));
    QVERIFY(method != QStringLiteral("Transcode"));
}

void PlaybackContractTest::theAuthTokenIsOnlySentToTheEmbyServer() {
    const EmbyStream stream(QStringLiteral("https://media.example"),
                            QStringLiteral("token"),
                            QStringLiteral("device"));
    QCOMPARE(stream.httpHeaderFieldsFor(QStringLiteral(
                 "https://media.example/Videos/item/stream.mkv")),
             QStringLiteral("X-Emby-Token: token"));
    // A direct link to a third-party CDN or tuner must not see the token.
    QVERIFY(stream.httpHeaderFieldsFor(QStringLiteral(
                "https://cdn.example/movie.mkv")).isEmpty());
    // Another port on the same host is a different endpoint.
    QVERIFY(stream.httpHeaderFieldsFor(QStringLiteral(
                "https://media.example:9000/Videos/item/stream.mkv")).isEmpty());
    // An explicit default port is the SAME endpoint as an omitted one: the
    // comparison normalises ports by scheme (QUrl::port() returns -1 when it
    // is omitted), so this must still receive the token.
    QCOMPARE(stream.httpHeaderFieldsFor(QStringLiteral(
                 "https://media.example:443/Videos/item/stream.mkv")),
             QStringLiteral("X-Emby-Token: token"));
    const EmbyStream withPort(QStringLiteral("https://media.example:443"),
                              QStringLiteral("token"),
                              QStringLiteral("device"));
    QCOMPARE(withPort.httpHeaderFieldsFor(QStringLiteral(
                 "https://media.example/Videos/item/stream.mkv")),
             QStringLiteral("X-Emby-Token: token"));
    // A different scheme (even with matching default port numbers) is not the
    // Emby server endpoint and must not leak the token.
    QVERIFY(stream.httpHeaderFieldsFor(QStringLiteral(
                "http://media.example/Videos/item/stream.mkv")).isEmpty());
    // Invalid / host-less URLs must not fall through to sending the token.
    QVERIFY(stream.httpHeaderFieldsFor(QStringLiteral("not-a-url")).isEmpty());
    QVERIFY(stream.httpHeaderFieldsFor(QString()).isEmpty());
}

void PlaybackContractTest::structuredMpvOptionsAreProtectedFromCustomOverrides() {
    // Every option name buildPlaybackMpvOptions() emits itself (and the
    // player-controlled properties) must be protected: a custom entry
    // appended at the end must never override the structured value.
    const QJsonObject custom{
        {QStringLiteral("keep-open"), QStringLiteral("OVERRIDE")},
        {QStringLiteral("sub-auto"), QStringLiteral("OVERRIDE")},
        {QStringLiteral("target-prim"), QStringLiteral("OVERRIDE")},
        {QStringLiteral("target-trc"), QStringLiteral("OVERRIDE")},
        {QStringLiteral("volume-max"), QStringLiteral("OVERRIDE")},
        {QStringLiteral("sub-fonts-dir"), QStringLiteral("OVERRIDE")},
        {QStringLiteral("sub-delay"), QStringLiteral("OVERRIDE")},
        {QStringLiteral("secondary-sub-delay"), QStringLiteral("OVERRIDE")},
    };
    const QVector<MpvOption> mapped = buildPlaybackMpvOptions(
        QJsonObject{{QStringLiteral("extraMpvOptions"), custom}});

    // Structured values win; the "OVERRIDE" sentinel never appears.
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("keep-open")).toString(),
             QStringLiteral("yes"));
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("sub-auto")).toString(),
             QStringLiteral("fuzzy"));
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("target-prim")).toString(),
             QStringLiteral("auto"));
    QCOMPARE(lastOptionValue(mapped, QStringLiteral("target-trc")).toString(),
             QStringLiteral("auto"));
    for (const MpvOption& option : mapped) {
        QVERIFY(option.value.toString() != QStringLiteral("OVERRIDE"));
    }
    // Keys not emitted by the structured mapping leave no option at all once
    // their custom entry is blocked.
    QCOMPARE(optionCount(mapped, QStringLiteral("volume-max")), 0);
    QCOMPARE(optionCount(mapped, QStringLiteral("sub-fonts-dir")), 0);
    QCOMPARE(optionCount(mapped, QStringLiteral("sub-delay")), 0);
    QCOMPARE(optionCount(mapped, QStringLiteral("secondary-sub-delay")), 0);
}

void PlaybackContractTest::directLinkTokenIsOnlyAddedForSameServerUrls() {
    const EmbyStream stream(QStringLiteral("https://media.example"),
                            QStringLiteral("token"),
                            QStringLiteral("device"));
    PlaybackUrlPolicy policy;
    policy.strmDirectLink = true;
    QString method;

    // Third-party absolute DirectStreamUrl: AddApiKeyToDirectStreamUrl must
    // NOT leak the Emby token (protocol §2.3).
    QJsonObject thirdParty{
        {QStringLiteral("Id"), QStringLiteral("source")},
        {QStringLiteral("SupportsDirectStream"), true},
        {QStringLiteral("DirectStreamUrl"),
         QStringLiteral("https://cdn.example/movie.mkv")},
        {QStringLiteral("AddApiKeyToDirectStreamUrl"), true},
    };
    QCOMPARE(stream.buildPlaybackUrl(QStringLiteral("item"), thirdParty,
                                     &method, policy),
             QStringLiteral("https://cdn.example/movie.mkv"));

    // Same-server absolute URL: the token is appended.
    QJsonObject sameServer = thirdParty;
    sameServer.insert(
        QStringLiteral("DirectStreamUrl"),
        QStringLiteral("https://media.example/Videos/item/stream.mkv"));
    const QString withKey = stream.buildPlaybackUrl(
        QStringLiteral("item"), sameServer, &method, policy);
    QVERIFY(withKey.contains(QStringLiteral("api_key=token")));

    // A URL already carrying an api_key must not receive a second one.
    sameServer.insert(
        QStringLiteral("DirectStreamUrl"),
        QStringLiteral(
            "https://media.example/Videos/item/stream.mkv?api_key=existing"));
    const QString existing = stream.buildPlaybackUrl(
        QStringLiteral("item"), sameServer, &method, policy);
    QVERIFY(!existing.contains(QStringLiteral("api_key=token")));
    QCOMPARE(existing.count(QStringLiteral("api_key=")), 1);
}

void PlaybackContractTest::danmakuXmlIsParsedInAscendingTimeOrder() {
    // A local XML may list comments out of order; parseDanmakuXml() must
    // return them sorted by time (DanmakuOverlay walks the list in order).
    const QByteArray xml = QByteArray(
        "<i>\n"
        "  <d p=\"30.00,1,25,16777215\" m=\"late\">late</d>\n"
        "  <d p=\"5.00,1,25,16777215\" m=\"early\">early</d>\n"
        "  <d p=\"20.00,1,25,16777215\" m=\"mid-a\">mid-a</d>\n"
        "  <d p=\"20.00,1,25,16777215\" m=\"mid-b\">mid-b</d>\n"
        "</i>\n");
    QString error;
    const QVector<DanmakuComment> comments = parseDanmakuXml(xml, &error);
    QVERIFY(error.isEmpty());
    QCOMPARE(comments.size(), 4);
    for (int i = 1; i < comments.size(); ++i) {
        QVERIFY(comments.at(i - 1).time <= comments.at(i).time);
    }
    QCOMPARE(comments.at(0).time, 5.0);
    QCOMPARE(comments.at(1).time, 20.0);
    QCOMPARE(comments.at(2).time, 20.0);
    QCOMPARE(comments.at(3).time, 30.0);
    // The sort is stable: equal timestamps keep their original relative order.
    QCOMPARE(comments.at(1).text, QStringLiteral("mid-a"));
    QCOMPARE(comments.at(2).text, QStringLiteral("mid-b"));
}

// --- PR1 scaffolding: ShellReporter encoders and the single writer -----------
// Implementations live after QTEST_APPLESS_MAIN / the moc include on purpose:
// this file already keeps a group of member definitions in that region.

namespace {

QJsonObject decodeAnyEvent(const QByteArray& line) {
    return decodeTrackEvent(line);
}

QString eventNameOf(const QByteArray& line) {
    return decodeAnyEvent(line).value(QStringLiteral("event")).toString();
}

/// Golden lines recorded from the retired Lua reporter by
/// tool/record_lua_baseline.py before the C++ writer replaced it. Staged next
/// to the test exe by player/CMakeLists.txt (CTest WORKING_DIRECTORY).
QJsonObject readUnitBaseline() {
    QFile file(QStringLiteral("unit_baseline.json"));
    if (!file.open(QIODevice::ReadOnly)) return {};
    return QJsonDocument::fromJson(file.readAll()).object();
}

QJsonObject goldenEvent(const QJsonObject& baseline, const QString& name) {
    const QByteArray line = baseline.value(QStringLiteral("events"))
                                .toObject()
                                .value(name)
                                .toString()
                                .toUtf8();
    return decodeAnyEvent(line);
}

/// QJsonObject::operator== ignores key order, so Qt's sorted JSON output can
/// be compared with the Lua golden (which was rebuilt with `event` first).
bool sameEvent(const QJsonObject& actual, const QJsonObject& expected,
               const QString& name) {
    if (actual == expected) return true;
    qWarning() << name << "actual=" << actual << "expected=" << expected;
    return false;
}

ShellReporter::Writer captureWriter(QList<QByteArray>& into) {
    return [&into](const QByteArray& line) { into.append(line); };
}

} // namespace

void PlaybackContractTest::wrapEventDefinesTheSingleEnvelope() {
    const QJsonObject body{{QStringLiteral("event"), QStringLiteral("x")}};
    QCOMPARE(wrapEvent(body),
             QByteArray("HILLS_MPV_EVENT:{\"event\":\"x\"}\n"));
    QCOMPARE(trackEventLine(QStringLiteral("audio-track"), 1),
             wrapEvent(QJsonObject{
                 {QStringLiteral("event"), QStringLiteral("audio-track")},
                 {QStringLiteral("emby_index"), 1}}));
    // Every existing encoder must keep producing the same bytes.
    QCOMPARE(routeChangedEventLine(QStringLiteral("r"), QStringLiteral("u")),
             wrapEvent(QJsonObject{
                 {QStringLiteral("event"), QStringLiteral("route-changed")},
                 {QStringLiteral("route_id"), QStringLiteral("r")},
                 {QStringLiteral("url"), QStringLiteral("u")}}));
}

void PlaybackContractTest::settingsChangedEventLineHasTheExpectedShape() {
    // This encoder had no coverage before the ShellReporter work.
    const QJsonObject settings{{QStringLiteral("volume"), 55}};
    const QJsonObject decoded =
        decodeAnyEvent(settingsChangedEventLine(settings));
    QCOMPARE(decoded.value(QStringLiteral("event")).toString(),
             QStringLiteral("settings-changed"));
    QCOMPARE(decoded.value(QStringLiteral("settings"))
                 .toObject()
                 .value(QStringLiteral("volume"))
                 .toInt(),
             55);
}

void PlaybackContractTest::rawEventLinesMatchTheLuaGoldenBaseline() {
    const QJsonObject baseline = readUnitBaseline();
    QCOMPARE(baseline.value(QStringLiteral("version")).toInt(), 1);
    QVERIFY(baseline.value(QStringLiteral("assertions"))
                .toObject()
                .value(QStringLiteral("all_seven_kinds_captured"))
                .toBool());

    StartFileEvent start;
    start.hasEntryId = true;
    start.entryId = 1;
    start.playlistPos = 1;
    const QByteArray startLine = startFileEventLine(start);
    QVERIFY(sameEvent(decodeAnyEvent(startLine),
                      goldenEvent(baseline, QStringLiteral("start-file")),
                      QStringLiteral("start-file")));
    QVERIFY(!startLine.contains("reason"));

    FileLoadedEvent loaded;
    loaded.playlistPos = 1;
    loaded.timePos = 1.0;
    loaded.mediaTitle = QStringLiteral("<str>");
    loaded.path = QStringLiteral("<str>");
    QVERIFY(sameEvent(decodeAnyEvent(fileLoadedEventLine(loaded)),
                      goldenEvent(baseline, QStringLiteral("file-loaded")),
                      QStringLiteral("file-loaded")));

    SeekEvent seek;
    seek.playlistPos = 1;
    seek.timePos = 1.0;
    QVERIFY(sameEvent(decodeAnyEvent(seekEventLine(seek)),
                      goldenEvent(baseline, QStringLiteral("seek")),
                      QStringLiteral("seek")));

    EndFileEvent end;
    end.hasEntryId = true;
    end.entryId = 1;
    end.playlistPos = 1;
    end.reasonCode = 3; // quit — matches the recorded Lua harness run
    end.timePos = 1.0;
    QVERIFY(sameEvent(decodeAnyEvent(endFileEventLine(end)),
                      goldenEvent(baseline, QStringLiteral("end-file")),
                      QStringLiteral("end-file")));
    end.errorString = QStringLiteral("loading failed");
    QVERIFY(sameEvent(
        decodeAnyEvent(endFileEventLine(end)),
        goldenEvent(baseline, QStringLiteral("end-file-with-error")),
        QStringLiteral("end-file-with-error")));

    TimePosEvent pos;
    pos.playlistPos = 1;
    pos.timePos = 1.0;
    QVERIFY(sameEvent(decodeAnyEvent(timePosEventLine(pos)),
                      goldenEvent(baseline, QStringLiteral("time-pos")),
                      QStringLiteral("time-pos")));

    PauseEvent pause;
    pause.playlistPos = 1;
    pause.paused = false;
    QVERIFY(sameEvent(decodeAnyEvent(pauseEventLine(pause)),
                      goldenEvent(baseline, QStringLiteral("pause")),
                      QStringLiteral("pause")));

    SpeedEvent speed;
    speed.playlistPos = 1;
    speed.speed = 1.0;
    QVERIFY(sameEvent(decodeAnyEvent(speedEventLine(speed)),
                      goldenEvent(baseline, QStringLiteral("speed")),
                      QStringLiteral("speed")));
}

void PlaybackContractTest::endFileReasonMapsMpvCodesToStrings() {
    QCOMPARE(endFileReasonString(0), QStringLiteral("eof"));
    QCOMPARE(endFileReasonString(2), QStringLiteral("stop"));
    QCOMPARE(endFileReasonString(3), QStringLiteral("quit"));
    QCOMPARE(endFileReasonString(4), QStringLiteral("error"));
    QCOMPARE(endFileReasonString(5), QStringLiteral("redirect"));
    QCOMPARE(endFileReasonString(99), QStringLiteral("unknown"));
    // Writing the numeric code would make player_events.dart's _asString
    // return null, and playback_reporter.dart would stop reporting Failed.
    EndFileEvent event;
    event.reasonCode = 4;
    const QJsonValue reason =
        decodeAnyEvent(endFileEventLine(event)).value(QStringLiteral("reason"));
    QVERIFY(reason.isString());
    QCOMPARE(reason.toString(), QStringLiteral("error"));
}

void PlaybackContractTest::endFileOmitsErrorWhenThereIsNone() {
    EndFileEvent event;
    event.reasonCode = 0;
    const QJsonObject without =
        decodeAnyEvent(endFileEventLine(event));
    QVERIFY(!without.contains(QStringLiteral("error")));
    event.errorString = QStringLiteral("loading failed");
    const QJsonObject with = decodeAnyEvent(endFileEventLine(event));
    const QJsonValue error = with.value(QStringLiteral("error"));
    QVERIFY(error.isString());
    QCOMPARE(error.toString(), QStringLiteral("loading failed"));
}

void PlaybackContractTest::windowChangedEncoderMatchesTheInlineWriter() {
    const QJsonObject decoded =
        decodeAnyEvent(windowChangedEventLine(10, 20, 1280, 720, true));
    QCOMPARE(decoded.value(QStringLiteral("event")).toString(),
             QStringLiteral("window-changed"));
    QCOMPARE(decoded.value(QStringLiteral("x")).toInt(), 10);
    QCOMPARE(decoded.value(QStringLiteral("y")).toInt(), 20);
    QCOMPARE(decoded.value(QStringLiteral("width")).toInt(), 1280);
    QCOMPARE(decoded.value(QStringLiteral("height")).toInt(), 720);
    QCOMPARE(decoded.value(QStringLiteral("maximized")).toBool(), true);
}

void PlaybackContractTest::reporterWritesWholeLinesThroughTheInjectedWriter() {
    QList<QByteArray> captured;
    ShellReporter reporter(nullptr, captureWriter(captured));
    reporter.reportTrack(QStringLiteral("audio-track"), 2);
    reporter.reportSettingsChanged(
        QJsonObject{{QStringLiteral("volume"), 55}});
    reporter.reportRouteChanged(QStringLiteral("r"), QStringLiteral("u"));
    reporter.reportWindowChanged(1, 2, 800, 600, false);
    QCOMPARE(captured.size(), 4);
    for (const QByteArray& line : captured) {
        QVERIFY(line.startsWith("HILLS_MPV_EVENT:"));
        QVERIFY(line.endsWith('\n'));
        QCOMPARE(line.count('\n'), 1);
    }
    QCOMPARE(eventNameOf(captured.at(0)), QStringLiteral("audio-track"));
    QCOMPARE(eventNameOf(captured.at(1)), QStringLiteral("settings-changed"));
    QCOMPARE(eventNameOf(captured.at(2)), QStringLiteral("route-changed"));
    QCOMPARE(eventNameOf(captured.at(3)), QStringLiteral("window-changed"));
}

void PlaybackContractTest::reporterFlushesPendingTimePosBeforeOtherEvents() {
    QList<QByteArray> captured;
    ShellReporter reporter(nullptr, captureWriter(captured));
    reporter.setTimePosIntervalMs(10000); // force a long pending window
    TimePosEvent pos;
    pos.playlistPos = 1;
    pos.timePos = 5.0;
    reporter.reportTimePos(pos); // immediate
    pos.timePos = 7.0;
    reporter.reportTimePos(pos); // pending
    EndFileEvent end;
    end.reasonCode = 0;
    end.playlistPos = 1;
    end.timePos = 7.0;
    reporter.reportEndFile(end);
    QCOMPARE(captured.size(), 3);
    QCOMPARE(eventNameOf(captured.at(0)), QStringLiteral("time-pos"));
    QCOMPARE(eventNameOf(captured.at(1)), QStringLiteral("time-pos"));
    QCOMPARE(eventNameOf(captured.at(2)), QStringLiteral("end-file"));
    QCOMPARE(decodeAnyEvent(captured.at(1))
                 .value(QStringLiteral("time_pos"))
                 .toDouble(),
             7.0);
}

void PlaybackContractTest::reporterThrottlesTimePosAndKeepsTheNewestValue() {
    QList<QByteArray> captured;
    ShellReporter reporter(nullptr, captureWriter(captured));
    reporter.setTimePosIntervalMs(30);
    TimePosEvent pos;
    pos.playlistPos = 1;
    for (int i = 1; i <= 10; ++i) {
        pos.timePos = static_cast<double>(i);
        reporter.reportTimePos(pos);
    }
    // A burst inside one 30ms window produces exactly one line.
    QCOMPARE(captured.size(), 1);
    QCOMPARE(decodeAnyEvent(captured.at(0))
                 .value(QStringLiteral("time_pos"))
                 .toDouble(),
             1.0);
    // Once the window closes, the next sample is written and must be the
    // newest value (10.0 pending is superseded by 11.0).
    QTest::qWait(60);
    pos.timePos = 11.0;
    reporter.reportTimePos(pos);
    QCOMPARE(captured.size(), 2);
    QCOMPARE(decodeAnyEvent(captured.at(1))
                 .value(QStringLiteral("time_pos"))
                 .toDouble(),
             11.0);
}

void PlaybackContractTest::reporterFlushesPendingTimePosOnDestruction() {
    QList<QByteArray> captured;
    {
        ShellReporter reporter(nullptr, captureWriter(captured));
        reporter.setTimePosIntervalMs(10000);
        TimePosEvent pos;
        pos.playlistPos = 1;
        pos.timePos = 1.0;
        reporter.reportTimePos(pos);
        pos.timePos = 2.0;
        reporter.reportTimePos(pos);
    }
    QCOMPARE(captured.size(), 2);
    QCOMPARE(decodeAnyEvent(captured.at(1))
                 .value(QStringLiteral("time_pos"))
                 .toDouble(),
             2.0);
}

void PlaybackContractTest::playlistPosPriorityMatchesTheRetiredLuaRules() {
    // B group: playlist-pos (>= 0) wins. A group: playlist-playing-pos wins
    // whenever the property exists.
    PlaylistPositions both;
    both.hasPlaylistPos = true;
    both.playlistPos = 2;
    both.hasPlayingPos = true;
    both.playingPos = 1;
    QCOMPARE(playlistPosForEvent(both), 2);
    QCOMPARE(playlistPosForBoundary(both), 1);

    PlaylistPositions onlyPlaylist;
    onlyPlaylist.hasPlaylistPos = true;
    onlyPlaylist.playlistPos = 3;
    QCOMPARE(playlistPosForEvent(onlyPlaylist), 3);
    QCOMPARE(playlistPosForBoundary(onlyPlaylist), 3);

    PlaylistPositions onlyPlaying;
    onlyPlaying.hasPlayingPos = true;
    onlyPlaying.playingPos = 1;
    QCOMPARE(playlistPosForEvent(onlyPlaying), 1);
    QCOMPARE(playlistPosForBoundary(onlyPlaying), 1);

    // A negative playlist-pos is invalid, so the B group falls back.
    PlaylistPositions negative;
    negative.hasPlaylistPos = true;
    negative.playlistPos = -1;
    negative.hasPlayingPos = true;
    negative.playingPos = 4;
    QCOMPARE(playlistPosForEvent(negative), 4);
    QCOMPARE(playlistPosForBoundary(negative), 4);

    // mp.get_property_number does NOT substitute its default for a real -1:
    // start-file / end-file must report -1 even though playlist-pos is 5.
    PlaylistPositions playingIsMinusOne;
    playingIsMinusOne.hasPlaylistPos = true;
    playingIsMinusOne.playlistPos = 5;
    playingIsMinusOne.hasPlayingPos = true;
    playingIsMinusOne.playingPos = -1;
    QCOMPARE(playlistPosForEvent(playingIsMinusOne), 5);
    QCOMPARE(playlistPosForBoundary(playingIsMinusOne), -1);

    QCOMPARE(playlistPosForEvent(PlaylistPositions{}), -1);
    QCOMPARE(playlistPosForBoundary(PlaylistPositions{}), -1);
}

void PlaybackContractTest::endFileErrorIsAStringAndReasonIsMapped() {
    EndFileEvent data;
    data.hasEntryId = true;
    data.entryId = 7;
    data.playlistPos = 0;
    data.reasonCode = 4; // MPV_END_FILE_REASON_ERROR
    data.errorString = QStringLiteral("loading failed");
    data.timePos = 12.5;
    const QJsonObject decoded = decodeAnyEvent(endFileEventLine(data));
    QCOMPARE(decoded.value(QStringLiteral("reason")).toString(),
             QStringLiteral("error"));
    QVERIFY(decoded.value(QStringLiteral("error")).isString());
    QCOMPARE(decoded.value(QStringLiteral("error")).toString(),
             QStringLiteral("loading failed"));
    QCOMPARE(decoded.value(QStringLiteral("playlist_entry_id")).toInt(), 7);
    QCOMPARE(decoded.value(QStringLiteral("time_pos")).toDouble(), 12.5);

    // No error key at all when mpv reports success.
    data.errorString.clear();
    QVERIFY(!decodeAnyEvent(endFileEventLine(data))
                 .contains(QStringLiteral("error")));
}

// --- S1: stdin startup frame -----------------------------------------------
// decodeStartupFrame() is a pure helper (no I/O), so the framing checks are
// testable directly. The deviceId presence check lives in
// loadStartupDataFromStdin(), NOT here and NOT in the frozen
// StartupData::parse(); startupFrameDecodesValidJson() pins that fact.

namespace {

QByteArray makeStartupFrameWithLength(const QByteArray& body,
                                      quint32 declaredLen) {
    QByteArray raw(4, '\0');
    qToLittleEndian<quint32>(declaredLen, raw.data());
    raw.append(body);
    return raw;
}

QByteArray makeStartupFrame(const QByteArray& body) {
    return makeStartupFrameWithLength(body,
                                      static_cast<quint32>(body.size()));
}

const char* const kValidStartupJson =
    "{\"playerConfig\":{\"embyServerUrl\":\"https://media.example\","
    "\"embyUserId\":\"user\",\"accessToken\":\"token\",\"deviceId\":\"dev\"},"
    "\"playbackData\":{\"ItemId\":\"item\",\"MediaSourceId\":\"src\","
    "\"MediaSources\":[]},\"playbackOptions\":{}}";

} // namespace

void PlaybackContractTest::startupFrameDecodesValidJson() {
    const QByteArray body(kValidStartupJson);
    const QByteArray raw = makeStartupFrame(body);
    QCOMPARE(decodeStartupFrame(raw), body);

    QJsonParseError err{};
    const QJsonDocument doc =
        QJsonDocument::fromJson(decodeStartupFrame(raw), &err);
    QVERIFY(err.error == QJsonParseError::NoError);
    QVERIFY(doc.isObject());
    QVERIFY(doc.object().value(QStringLiteral("playerConfig")).isObject());
    QVERIFY(doc.object().value(QStringLiteral("playbackData")).isObject());

    // A frame with no deviceId is still a *valid frame*: decodeStartupFrame()
    // does not check it, and the frozen StartupData::parse() does not either.
    // The presence check is deliberately in loadStartupDataFromStdin().
    QByteArray noDeviceId(kValidStartupJson);
    noDeviceId.replace(QByteArray(",\"deviceId\":\"dev\""), QByteArray());
    QVERIFY(!noDeviceId.contains("deviceId"));
    const QByteArray noDeviceFrame = makeStartupFrame(noDeviceId);
    QCOMPARE(decodeStartupFrame(noDeviceFrame), noDeviceId);
    const StartupData parsed =
        StartupData::parse(QString::fromUtf8(noDeviceId));
    QVERIFY(parsed.config.deviceId.isEmpty());
}

void PlaybackContractTest::startupFrameRejectsShortHeader() {
    for (int size = 0; size < 4; ++size) {
        const QByteArray raw(size, '\0');
        QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(raw), StartupDataError);
    }
    // A 3-byte buffer that could be a partial length header is still rejected.
    const QByteArray threeBytes("abc");
    QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(threeBytes),
                             StartupDataError);
}

void PlaybackContractTest::startupFrameRejectsOversizedLength() {
    constexpr quint32 kMax = 8u * 1024u * 1024u;
    // Zero and anything above the 8 MiB cap are rejected before any body read.
    const QByteArray zeroLen = makeStartupFrameWithLength(QByteArray(), 0);
    QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(zeroLen), StartupDataError);
    const QByteArray tooBig =
        makeStartupFrameWithLength(QByteArray("{}"), kMax + 1);
    QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(tooBig), StartupDataError);
    const QByteArray maxU32 =
        makeStartupFrameWithLength(QByteArray(), 0xffffffffu);
    QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(maxU32), StartupDataError);
}

void PlaybackContractTest::startupFrameRejectsBodyLengthMismatch() {
    // Header declares 10 bytes; body is short (truncated) or long.
    const QByteArray shortBody =
        makeStartupFrameWithLength(QByteArray("{}", 2), 10);
    QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(shortBody),
                             StartupDataError);
    const QByteArray longBody =
        makeStartupFrameWithLength(QByteArray("0123456789", 10), 9);
    QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(longBody),
                             StartupDataError);
    // Declared length is right but there are trailing bytes after the frame.
    QByteArray withExtra = makeStartupFrame(QByteArray("{}"));
    withExtra.append('x');
    QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(withExtra),
                             StartupDataError);
}

void PlaybackContractTest::startupFrameRejectsMalformedJson() {
    const QByteArray garbage = makeStartupFrame(QByteArray("not json"));
    QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(garbage), StartupDataError);
    const QByteArray array("[1,2,3]");
    const QByteArray arrayFrame = makeStartupFrame(array);
    QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(arrayFrame),
                             StartupDataError);
    const QByteArray missing("{\"playerConfig\":{}}");
    const QByteArray missingFrame = makeStartupFrame(missing);
    QVERIFY_EXCEPTION_THROWN(decodeStartupFrame(missingFrame),
                             StartupDataError);
}
