#include "playlist_model.h"

#include "playback_contract.h"

namespace seal {

PlaylistModel::PlaylistModel(QObject* parent) : QAbstractListModel(parent) {}

int PlaylistModel::rowCount(const QModelIndex& parent) const {
    return parent.isValid() ? 0 : static_cast<int>(m_items.size());
}

QVariant PlaylistModel::data(const QModelIndex& index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_items.size()) {
        return {};
    }
    const QJsonObject item = m_items.at(index.row()).toObject();
    const QJsonObject userData =
        item.value(QStringLiteral("UserData")).toObject();
    switch (role) {
    case ItemIdRole:
        return item.value(QStringLiteral("Id")).toString();
    case TitleRole:
        return playlistRowTitle(item);
    case RuntimeRole: {
        const QJsonValue ticks = item.value(QStringLiteral("RunTimeTicks"));
        if (!ticks.isDouble()) return QString();
        const qint64 minutes =
            static_cast<qint64>(ticks.toDouble() / 10000000.0 / 60.0);
        return minutes > 0 ? QStringLiteral("%1 min").arg(minutes) : QString();
    }
    case ImageUrlRole: {
        if (!m_imageUrl) return QString();
        const QString tag = item.value(QStringLiteral("ImageTags"))
                                .toObject()
                                .value(QStringLiteral("Primary"))
                                .toString();
        if (tag.isEmpty()) return QString();
        return m_imageUrl(item.value(QStringLiteral("Id")).toString(), tag);
    }
    case PlayedRole:
        return userData.value(QStringLiteral("Played")).toBool(false);
    case PlayedPercentRole:
        return userData.value(QStringLiteral("PlayedPercentage")).toDouble(0.0);
    case IsCurrentRole:
        return index.row() == m_currentIndex;
    default:
        return {};
    }
}

QHash<int, QByteArray> PlaylistModel::roleNames() const {
    return {
        {ItemIdRole, "itemId"},         {TitleRole, "title"},
        {RuntimeRole, "runtime"},       {ImageUrlRole, "imageUrl"},
        {PlayedRole, "played"},         {PlayedPercentRole, "playedPercent"},
        {IsCurrentRole, "isCurrent"},
    };
}

void PlaylistModel::setImageUrlResolver(ImageUrlResolver resolver) {
    m_imageUrl = std::move(resolver);
}

void PlaylistModel::setItems(const QJsonArray& items) {
    beginResetModel();
    m_items = items;
    endResetModel();
    emit countChanged();
    updateCurrentIndex();
}

QJsonObject PlaylistModel::itemAt(int index) const {
    if (index < 0 || index >= m_items.size()) return {};
    return m_items.at(index).toObject();
}

void PlaylistModel::setCurrentItem(const QJsonObject& item) {
    m_current = item;
    updateCurrentIndex();
}

void PlaylistModel::updateCurrentIndex() {
    const int previous = m_currentIndex;
    m_currentIndex = playlistIndexOf(m_items, m_current);
    if (previous != m_currentIndex) {
        if (previous >= 0 && previous < m_items.size()) {
            emit dataChanged(index(previous), index(previous), {IsCurrentRole});
        }
        if (m_currentIndex >= 0) {
            emit dataChanged(index(m_currentIndex), index(m_currentIndex),
                             {IsCurrentRole});
        }
    }
    // hasNext/hasPrevious also depend on the list size, so always notify.
    emit currentIndexChanged();
}

} // namespace seal
