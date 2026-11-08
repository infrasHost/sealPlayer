#pragma once

#include <QAbstractListModel>
#include <QUrl>
#include <QVector>

#include "emby_stream.h"

namespace seal {

class MpvPlayer;

/// Exposes the audio / subtitle tracks of the current MediaSource to QML and
/// drives selection through MpvPlayer.
///
/// Track index mapping: Emby numbers all streams of a source in one sequence
/// (video, audio, subtitle share the `Index` space). mpv numbers audio and
/// subtitle tracks separately, each starting at 1, in file order. For a
/// direct-played/remuxed container the embedded tracks keep their relative
/// order, so we map by *ordinal within kind*: the Nth audio stream in Emby ==
/// mpv aid N. External subtitles are added via sub-add and mpv assigns them the
/// next sid, which we capture from the add order.
class TrackModel : public QAbstractListModel {
    Q_OBJECT
    // Not a QML_ELEMENT: QML only reads this via a property on TrackController
    // and never instantiates it, so no registration is needed. (Registering it
    // with QML_UNCREATABLE tripped MSVC C2737 on the generated staticMetaObject.)
    // `count` lets QML check emptiness (rowCount() is not QML-invokable).
    Q_PROPERTY(int count READ count NOTIFY countChanged)
public:
    enum Roles {
        IndexRole = Qt::UserRole + 1, // Emby stream index
        LabelRole,
        LanguageRole,
        CodecRole,
        IsDefaultRole,
        IsForcedRole,
        IsExternalRole,
        SelectedRole,
    };

    explicit TrackModel(QObject* parent = nullptr);

    int rowCount(const QModelIndex& parent = QModelIndex()) const override;
    QVariant data(const QModelIndex& index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    int count() const { return static_cast<int>(m_tracks.size()); }

    void setTracks(const QVector<TrackInfo>& tracks);
    void setSelectedRow(int row);
    int selectedRow() const { return m_selectedRow; }

    const QVector<TrackInfo>& tracks() const { return m_tracks; }

signals:
    void countChanged();

private:
    QVector<TrackInfo> m_tracks;
    int m_selectedRow = -1;
};

/// Owns the two TrackModels and applies selections to the player.
class TrackController : public QObject {
    Q_OBJECT
    // Not a QML_ELEMENT: exposed to QML only as PlaybackSession.tracks (a
    // property), never instantiated in QML — so no registration is needed.
    Q_PROPERTY(seal::TrackModel* audioTracks READ audioModel CONSTANT)
    Q_PROPERTY(seal::TrackModel* subtitleTracks READ subtitleModel CONSTANT)
    Q_PROPERTY(seal::TrackModel* secondarySubtitleTracks READ secondarySubtitleModel CONSTANT)

public:
    TrackController(MpvPlayer* player, EmbyStream stream, QString itemId,
                    QString mediaSourceId, QObject* parent = nullptr);

    TrackModel* audioModel() { return &m_audio; }
    TrackModel* subtitleModel() { return &m_subtitle; }
    TrackModel* secondarySubtitleModel() { return &m_secondarySubtitle; }

    /// Populate the models from a MediaSource object (PascalCase JSON).
    void loadFromSource(const QJsonObject& source);

    /// Point the controller at another item / media source (in-player episode
    /// or version switch) and reload the models from [source].
    void retarget(const QString& itemId, const QString& mediaSourceId,
                  const QJsonObject& source);

    /// Select the Nth audio track (row in the audio model).
    Q_INVOKABLE void selectAudioRow(int row);

    /// Select the Nth subtitle track (row in the subtitle model). Row -1 (or the
    /// synthetic "Off" row) disables subtitles. External subtitles are loaded
    /// via sub-add on first selection.
    Q_INVOKABLE void selectSubtitleRow(int row);
    Q_INVOKABLE void selectSecondarySubtitleRow(int row);

    /// Add a local subtitle file (file:// URL or path) as a new external
    /// track and select it as the primary (or secondary) subtitle.
    Q_INVOKABLE void addLocalSubtitle(const QUrl& file, bool secondary);

    /// [embeddedAudioCount] > 0: the file's audio is played from a second
    /// connection to the same URL, which mpv lists after the file's own
    /// tracks (aid N+1..2N). 0 = normal single connection.
    void setSplitAudioTrackCount(int embeddedAudioCount) {
        m_splitAudioCount = embeddedAudioCount;
    }

    /// Default audio / subtitle selection from the source's Default* indices.
    void applyDefaults(int defaultAudioIndex, int defaultSubtitleIndex,
                       int secondarySubtitleIndex = -1);

signals:
    /// Emitted after a successful audio track change (for shell reporting).
    void audioTrackChanged(int embyIndex);
    /// Emitted after a successful subtitle track change (embyIndex = -1 = off).
    void subtitleTrackChanged(int embyIndex);
    void secondarySubtitleTrackChanged(int embyIndex);

private:
    // Map an audio row to the mpv aid (1-based ordinal within audio tracks).
    int audioMpvId(int row) const;

    // Map a subtitle row to the mpv sid. Row 0 is the synthetic "Off", so a
    // real subtitle at row R is the Rth embedded subtitle → sid R (1-based).
    int subtitleMpvOrdinal(int row) const;

    MpvPlayer* m_player;
    EmbyStream m_stream;

public:
    /// Server route switch: subtitle URLs must use the new base.
    void setServerUrl(const QString& serverUrl) { m_stream.setServerUrl(serverUrl); }
    QString m_itemId;
    QString m_mediaSourceId;

    TrackModel m_audio;
    TrackModel m_subtitle;
    TrackModel m_secondarySubtitle;

    // Track which external subtitle rows have been sub-added, and the sid mpv
    // assigned. Key = subtitle model row.
    QHash<int, int> m_externalSid;
    int m_nextExternalSid = 0; // assigned lazily as we sub-add
    int m_embeddedSubtitleCount = 0;
    int m_localSubtitleCount = 0;
    int m_splitAudioCount = 0;

    // sid of the first sub-added subtitle minus one. The split audio
    // connection opens the file a second time, so mpv lists its embedded
    // subtitles twice.
    int subtitleSidBase() const {
        return m_embeddedSubtitleCount * (m_splitAudioCount > 0 ? 2 : 1);
    }
};

} // namespace seal
