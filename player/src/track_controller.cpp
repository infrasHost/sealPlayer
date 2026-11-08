#include "track_controller.h"

#include <QFileInfo>

#include "mpv_player.h"

namespace seal {

// ---------------------------------------------------------------------------
// TrackModel
// ---------------------------------------------------------------------------

TrackModel::TrackModel(QObject* parent) : QAbstractListModel(parent) {}

int TrackModel::rowCount(const QModelIndex& parent) const {
    if (parent.isValid()) return 0;
    return static_cast<int>(m_tracks.size());
}

QVariant TrackModel::data(const QModelIndex& index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_tracks.size()) {
        return {};
    }
    const TrackInfo& t = m_tracks.at(index.row());
    switch (role) {
    case IndexRole:
        return t.index;
    case LabelRole:
        return t.label;
    case LanguageRole:
        return t.language;
    case CodecRole:
        return t.codec;
    case IsDefaultRole:
        return t.isDefault;
    case IsForcedRole:
        return t.isForced;
    case IsExternalRole:
        return t.isExternal;
    case SelectedRole:
        return index.row() == m_selectedRow;
    default:
        return {};
    }
}

QHash<int, QByteArray> TrackModel::roleNames() const {
    return {
        {IndexRole, "embyIndex"},   {LabelRole, "label"},
        {LanguageRole, "language"}, {CodecRole, "codec"},
        {IsDefaultRole, "isDefault"}, {IsForcedRole, "isForced"},
        {IsExternalRole, "isExternal"}, {SelectedRole, "selected"},
    };
}

void TrackModel::setTracks(const QVector<TrackInfo>& tracks) {
    beginResetModel();
    m_tracks = tracks;
    m_selectedRow = -1;
    endResetModel();
}

void TrackModel::setSelectedRow(int row) {
    if (row == m_selectedRow) return;
    const int prev = m_selectedRow;
    m_selectedRow = row;
    if (prev >= 0 && prev < m_tracks.size()) {
        const QModelIndex i = index(prev);
        emit dataChanged(i, i, {SelectedRole});
    }
    if (row >= 0 && row < m_tracks.size()) {
        const QModelIndex i = index(row);
        emit dataChanged(i, i, {SelectedRole});
    }
}

// ---------------------------------------------------------------------------
// TrackController
// ---------------------------------------------------------------------------

TrackController::TrackController(MpvPlayer* player, EmbyStream stream,
                                 QString itemId, QString mediaSourceId,
                                 QObject* parent)
    : QObject(parent),
      m_player(player),
      m_stream(std::move(stream)),
      m_itemId(std::move(itemId)),
      m_mediaSourceId(std::move(mediaSourceId)) {}

void TrackController::loadFromSource(const QJsonObject& source) {
    m_audio.setTracks(EmbyStream::audioTracks(source));

    // Prepend a synthetic "Off" entry for subtitles at row 0.
    QVector<TrackInfo> subs;
    TrackInfo off;
    off.index = -1;
    off.label = QStringLiteral("Off");
    subs.push_back(off);
    subs += EmbyStream::subtitleTracks(source);
    m_subtitle.setTracks(subs);
    m_secondarySubtitle.setTracks(subs);

    m_externalSid.clear();
    m_nextExternalSid = 0;
    m_embeddedSubtitleCount = 0;
    for (int row = 1; row < subs.size(); ++row) {
        const TrackInfo& sub = subs.at(row);
        if (!sub.isExternal &&
            sub.deliveryMethod != QStringLiteral("External")) {
            ++m_embeddedSubtitleCount;
        }
    }
}

void TrackController::retarget(const QString& itemId,
                               const QString& mediaSourceId,
                               const QJsonObject& source) {
    m_itemId = itemId;
    m_mediaSourceId = mediaSourceId;
    loadFromSource(source);
}

int TrackController::audioMpvId(int row) const {
    // The Nth audio track in Emby order maps to mpv aid N (1-based). This holds
    // for direct play / remux where embedded audio keeps its relative order.
    // With a split audio connection the same tracks are listed again after
    // the file's own ones, and those are the ones to play.
    if (m_splitAudioCount > 0 && row < m_splitAudioCount) {
        return m_splitAudioCount + row + 1;
    }
    return row + 1;
}

int TrackController::subtitleMpvOrdinal(int row) const {
    // Row 0 is the synthetic "Off"; a real subtitle at row R is the Rth
    // subtitle track in file order → mpv sid R (1-based). This holds for
    // embedded subtitles on a direct-played/remuxed source.
    return row;
}

void TrackController::selectAudioRow(int row) {
    if (row < 0 || row >= m_audio.tracks().size()) return;
    m_player->setAudioTrack(audioMpvId(row));
    m_audio.setSelectedRow(row);
    emit audioTrackChanged(m_audio.tracks().at(row).index);
}

void TrackController::selectSubtitleRow(int row) {
    // Row 0 is the synthetic "Off".
    if (row <= 0) {
        m_player->setSubtitleTrack(-1);
        m_subtitle.setSelectedRow(0);
        emit subtitleTrackChanged(-1);
        return;
    }
    if (row >= m_subtitle.tracks().size()) return;

    const TrackInfo& sub = m_subtitle.tracks().at(row);

    // External subtitles are fetched from the server and sub-added on first
    // use; embedded subtitles are selected by their ordinal-derived sid.
    if (sub.isExternal || sub.deliveryMethod == QStringLiteral("External")) {
        if (!m_externalSid.contains(row)) {
            const QString url =
                m_stream.buildSubtitleUrl(m_itemId, m_mediaSourceId, sub);
            m_player->addSubtitle(url, sub.label, sub.language);
            // sub-add with "select" makes it the active track; we don't get the
            // exact sid back synchronously, but mpv keeps it selected. Record a
            // sentinel so we don't re-add on reselect.
            m_externalSid.insert(
                row, subtitleSidBase() + ++m_nextExternalSid);
        } else {
            // Re-select a previously added external track. mpv assigns external
            // sids after embedded ones; ordinal fallback below covers most
            // single-external-subtitle cases.
            m_player->setSubtitleTrack(m_externalSid.value(row));
        }
    } else {
        m_player->setSubtitleTrack(subtitleMpvOrdinal(row));
    }

    m_subtitle.setSelectedRow(row);
    emit subtitleTrackChanged(sub.index);
}

void TrackController::selectSecondarySubtitleRow(int row) {
    if (row <= 0) {
        m_player->setSecondarySubtitleTrack(-1);
        m_secondarySubtitle.setSelectedRow(0);
        emit secondarySubtitleTrackChanged(-1);
        return;
    }
    if (row >= m_secondarySubtitle.tracks().size()) return;

    const TrackInfo& sub = m_secondarySubtitle.tracks().at(row);
    if (sub.isExternal || sub.deliveryMethod == QStringLiteral("External")) {
        if (!m_externalSid.contains(row)) {
            const int expectedId =
                subtitleSidBase() + ++m_nextExternalSid;
            const QString url =
                m_stream.buildSubtitleUrl(m_itemId, m_mediaSourceId, sub);
            m_player->addSecondarySubtitle(url, sub.label, sub.language,
                                           expectedId);
            m_externalSid.insert(row, expectedId);
        } else {
            m_player->setSecondarySubtitleTrack(m_externalSid.value(row));
        }
    } else {
        m_player->setSecondarySubtitleTrack(subtitleMpvOrdinal(row));
    }
    m_secondarySubtitle.setSelectedRow(row);
    emit secondarySubtitleTrackChanged(sub.index);
}

void TrackController::addLocalSubtitle(const QUrl& file, bool secondary) {
    const QString path = file.isLocalFile() ? file.toLocalFile() : file.toString();
    if (path.isEmpty()) return;
    const QString name = QFileInfo(path).fileName();

    // Append as an external row to both subtitle models (row index is shared).
    TrackInfo track;
    track.index = -1000 - m_localSubtitleCount++; // synthetic, never an Emby index
    track.label = name;
    track.isExternal = true;
    track.deliveryMethod = QStringLiteral("Local");
    QVector<TrackInfo> subs = m_subtitle.tracks();
    subs.push_back(track);
    const int row = static_cast<int>(subs.size()) - 1;
    const int selectedPrimary = m_subtitle.selectedRow();
    const int selectedSecondary = m_secondarySubtitle.selectedRow();
    m_subtitle.setTracks(subs);
    m_secondarySubtitle.setTracks(subs);
    m_subtitle.setSelectedRow(selectedPrimary);
    m_secondarySubtitle.setSelectedRow(selectedSecondary);

    const int sid = subtitleSidBase() + ++m_nextExternalSid;
    m_externalSid.insert(row, sid);
    if (secondary) {
        m_player->addSecondarySubtitle(path, name, QString(), sid);
        m_secondarySubtitle.setSelectedRow(row);
        emit secondarySubtitleTrackChanged(-1);
    } else {
        m_player->addSubtitle(path, name, QString());
        m_subtitle.setSelectedRow(row);
        emit subtitleTrackChanged(-1);
    }
}

void TrackController::applyDefaults(int defaultAudioIndex,
                                    int defaultSubtitleIndex,
                                    int secondarySubtitleIndex) {
    // Select the audio row whose Emby index matches the source default.
    const auto& audio = m_audio.tracks();
    for (int row = 0; row < audio.size(); ++row) {
        if (audio.at(row).index == defaultAudioIndex) {
            selectAudioRow(row);
            break;
        }
    }
    if (defaultSubtitleIndex < 0) {
        selectSubtitleRow(0);
    } else {
        const auto& subs = m_subtitle.tracks();
        for (int row = 1; row < subs.size(); ++row) { // skip Off
            if (subs.at(row).index == defaultSubtitleIndex) {
                selectSubtitleRow(row);
                break;
            }
        }
    }
    if (secondarySubtitleIndex < 0) {
        selectSecondarySubtitleRow(0);
    } else {
        const auto& secondary = m_secondarySubtitle.tracks();
        for (int row = 1; row < secondary.size(); ++row) {
            if (secondary.at(row).index == secondarySubtitleIndex) {
                selectSecondarySubtitleRow(row);
                break;
            }
        }
    }
}

} // namespace seal
