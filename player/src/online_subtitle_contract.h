#pragma once

#include <QJsonObject>
#include <QList>
#include <QString>

namespace seal {

/// Online subtitle search contract (pure functions; mirrors the reference
/// OnlineSubtitleManager's providers):
///   OpenSubtitles REST v1  GET  https://api.opensubtitles.com/api/v1/subtitles
///                          POST https://api.opensubtitles.com/api/v1/download
///   ASSRT                  GET  https://api.assrt.net/v1/sub/search
///                          GET  https://api.assrt.net/v1/sub/detail
/// Both need a per-user credential (OpenSubtitles `Api-Key`, ASSRT `token`),
/// supplied by the shell in playbackOptions.onlineSubtitles.

enum class OnlineSubtitleProvider { OpenSubtitles = 0, Assrt = 1 };

/// OpenSubtitles `languages` filter; ASSRT has no language parameter.
enum class OnlineSubtitleLanguage {
    SimplifiedChinese = 0,
    TraditionalChinese = 1,
    English = 2,
    Japanese = 3,
    Korean = 4,
};

/// OpenSubtitles language code for the filter menu (`zh-CN`, `en`, …).
QString openSubtitlesLanguageCode(int language);

/// One downloadable file inside a result: OpenSubtitles `files[].file_id`
/// (resolved to a link via /download) or an ASSRT `filelist[]` entry with a
/// direct URL.
struct OnlineSubtitleFile {
    QString id;
    QString fileName;
    QString url; // ASSRT only; OpenSubtitles resolves the link on download
};

struct OnlineSubtitleResult {
    int provider = 0;
    QString id;
    QString title;
    QString comments;
    QString subtitleFormat;
    QString language;
    int downloadCount = 0;
    QString imageUrl;
    QList<OnlineSubtitleFile> files;

    QVariantMap toVariant() const;
    static OnlineSubtitleResult fromVariant(const QVariantMap& map);
};

struct OnlineSubtitleSearchPage {
    QList<OnlineSubtitleResult> results;
    bool hasMore = false;
    QString error; // non-empty: the response was an API error
};

/// `GET /api/v1/subtitles` response: `data[].attributes` (release, comments,
/// language, format, download_count, related_links[].img_url, files[]).
OnlineSubtitleSearchPage parseOpenSubtitlesSearch(const QJsonObject& body);

/// `POST /api/v1/download` response: `link` + `file_name`; empty link with an
/// error string when the quota is exhausted or the id was rejected.
struct OnlineSubtitleDownloadLink {
    QString link;
    QString fileName;
    QString error;
};
OnlineSubtitleDownloadLink parseOpenSubtitlesDownload(const QJsonObject& body);

/// `GET /v1/sub/search` response: `status` (0 = ok) + `sub.subs[]`.
/// [requested] is the `cnt` sent; a full page means there may be more.
OnlineSubtitleSearchPage parseAssrtSearch(const QJsonObject& body,
                                          int requested);

/// `GET /v1/sub/detail`: `sub.subs[0]` with `filelist[]` (per-file URLs) and
/// the archive `url`/`filename`. [base] is the search row being detailed.
OnlineSubtitleResult parseAssrtDetail(const QJsonObject& body,
                                      const OnlineSubtitleResult& base,
                                      QString* error);

/// Human readable message for an ASSRT status code (documented API errors).
QString assrtErrorMessage(int status, const QString& serverMessage);

/// Default search keyword for an Emby item: series name plus `SxxEyy` for
/// episodes, otherwise the item name.
QString subtitleSearchKeyword(const QJsonObject& item);

/// Compressed containers mpv cannot load directly.
bool isArchiveFileName(const QString& name);

/// Safe local file name for a downloaded subtitle (path separators and
/// query strings stripped; falls back to [fallback] when nothing usable).
QString subtitleLocalFileName(const QString& name, const QString& fallback);

} // namespace seal
