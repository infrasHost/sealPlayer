#pragma once

#include <QByteArray>
#include <QDateTime>
#include <QJsonObject>
#include <QList>
#include <QString>
#include <QVariantMap>
#include <QVector>

namespace seal {

/// A single danmaku comment.
///
/// `mode` follows the dandanplay convention: 1 = scrolling, 4 = pinned to the
/// bottom, 5 = pinned to the top. `color` is a 24 bit RGB value.
struct DanmakuComment {
    qint64 id = 0;
    double time = 0.0; ///< seconds
    QString text;
    int mode = 1;
    int color = 0xFFFFFF;
    int size = 25; ///< font size hint carried by the dandanplay XML format
    int count = 1; ///< number of merged duplicates
};

/// One search hit of the dandanplay anime search.
struct DanmakuAnime {
    int animeId = 0;
    QString animeTitle;
    QString typeDescription;
    int episodeCount = 0;
    QString imageUrl;
    QString danmuName;
    QString danmuUrl;
};

/// One episode of a dandanplay series.
struct DanmakuEpisode {
    qint64 episodeId = 0;
    QString episodeTitle;
    QString episodeNumber;
};

/// One candidate returned by the dandanplay file match endpoint.
struct DanmakuMatch {
    int animeId = 0;
    QString animeTitle;
    qint64 episodeId = 0;
    QString episodeTitle;
    double shift = 0.0; ///< seconds the danmaku should be shifted by
    QString typeDescription;
};

/// User settings of the danmaku feature (persisted in `danmu_config.ini`).
struct DanmakuSettings {
    bool enabled = true;
    double opacity = 1.0;    ///< 0 .. 1
    double scale = 1.0;      ///< 0.1 .. 3
    double scrollSpeed = 1.0;///< 0.1 .. 3
    int maxScrollLines = 10; ///< 0 .. 20
    int maxTopLines = 5;     ///< 0 .. 20
    int maxBottomLines = 5;  ///< 0 .. 20
    int maxOnScreen = 100;   ///< maximum number of comments on screen
    int syncOffsetMs = 0;    ///< -36000 .. 36000
    bool bold = false;
    bool mergeDuplicates = false;
    int chConvert = 0;       ///< 0 off, 1 simplified, 2 traditional
    QString apiUrl = QStringLiteral("https://api.dandanplay.net");
    QString appId;
    QString appSecret;

    QVariantMap toMap() const;
    static DanmakuSettings fromMap(const QVariantMap& map);
    /// Force every value back into its supported range.
    void clamp();
};

/// Parse the dandanplay XML format (`<d p="time,mode,size,color" m="…">`).
QVector<DanmakuComment> parseDanmakuXml(const QByteArray& xml, QString* error);

/// Serialise comments back into the dandanplay XML format.
QByteArray buildDanmakuXml(const QVector<DanmakuComment>& comments);

/// Merge comments with the same text that are less than half a second apart.
/// The merged comment keeps the earliest time and counts the repetitions.
QVector<DanmakuComment> mergeDuplicateComments(
    const QVector<DanmakuComment>& comments);

/// Parse the `comments` array of a dandanplay comment response. There the
/// `p` field carries "time,mode,color,userId" (a different order than in the
/// XML format).
QVector<DanmakuComment> parseDandanplayComments(const QByteArray& body,
                                                QString* error);

/// Parse the `animes` array of a dandanplay search response.
QList<DanmakuAnime> parseDandanplaySearch(const QByteArray& body, QString* error);

/// Parse the `bangumi.episodes` array of a dandanplay series response.
QList<DanmakuEpisode> parseDandanplayBangumi(const QByteArray& body,
                                              QString* error);

/// Parse the `matches` array of a dandanplay match response.
QList<DanmakuMatch> parseDandanplayMatch(const QByteArray& body, QString* error);

/// base64(sha256(appId + timestamp + path + appSecret)) — the signature the
/// dandanplay API expects in the `X-Signature` header.
QString dandanplaySignature(const QString& appId, qint64 timestamp,
                             const QString& path, const QString& appSecret);

/// Strip characters that are not allowed in a file name.
QString sanitizeDanmakuFileName(const QString& title);

/// `Hills_Danmaku_<title>_<timestamp>.xml`
QString danmakuExportFileName(const QString& title, const QDateTime& when);

/// Series name of the playing item — what the dandanplay search expects.
QString danmakuSearchKeyword(const QJsonObject& item);

/// Best guess at the media file name of the playing item; used to match the
/// file against dandanplay.
QString danmakuFileName(const QJsonObject& item);

} // namespace seal
