#pragma once

#include <QAbstractListModel>
#include <QJsonArray>
#include <QJsonObject>
#include <QString>

#include <functional>

namespace seal {

/// Episodes / items available for in-player switching, exposed to QML as a
/// list model (PlaylistPanel.qml) plus current-index bookkeeping for the
/// previous / next buttons and auto-advance at end of file.
///
/// Items are Emby BaseItemDto JSON (PascalCase). Image URLs are resolved via
/// [imageUrlResolver] so the model stays independent of the HTTP client.
class PlaylistModel : public QAbstractListModel {
    Q_OBJECT
    // Not a QML_ELEMENT: reached only through PlaybackSession.playlist.
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(int currentIndex READ currentIndex NOTIFY currentIndexChanged)
    Q_PROPERTY(bool hasNext READ hasNext NOTIFY currentIndexChanged)
    Q_PROPERTY(bool hasPrevious READ hasPrevious NOTIFY currentIndexChanged)

public:
    enum Roles {
        ItemIdRole = Qt::UserRole + 1,
        TitleRole,       // "S1E2 · Name"
        RuntimeRole,     // "42 min" (empty when unknown)
        ImageUrlRole,    // Primary image (episode thumb) or empty
        PlayedRole,      // UserData.Played
        PlayedPercentRole, // UserData.PlayedPercentage (0..100)
        IsCurrentRole,
    };

    using ImageUrlResolver =
        std::function<QString(const QString& itemId, const QString& tag)>;

    explicit PlaylistModel(QObject* parent = nullptr);

    int rowCount(const QModelIndex& parent = QModelIndex()) const override;
    QVariant data(const QModelIndex& index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    void setImageUrlResolver(ImageUrlResolver resolver);

    /// Replace the list. Keeps the current item selected when it is present in
    /// the new list (matched by Id, then by series/season/episode numbers).
    void setItems(const QJsonArray& items);
    const QJsonArray& items() const { return m_items; }
    QJsonObject itemAt(int index) const;

    /// Mark [item] as the one being played (it need not be in the list).
    void setCurrentItem(const QJsonObject& item);

    int count() const { return static_cast<int>(m_items.size()); }
    int currentIndex() const { return m_currentIndex; }
    bool hasNext() const {
        return m_currentIndex >= 0 && m_currentIndex + 1 < m_items.size();
    }
    bool hasPrevious() const { return m_currentIndex > 0; }

signals:
    void countChanged();
    void currentIndexChanged();

private:
    void updateCurrentIndex();

    QJsonArray m_items;
    QJsonObject m_current;
    int m_currentIndex = -1;
    ImageUrlResolver m_imageUrl;
};

} // namespace seal
