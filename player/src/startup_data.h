#pragma once

#include <QByteArray>
#include <QJsonArray>
#include <QJsonObject>
#include <QString>

#include <stdexcept>

namespace seal {

/// Thrown when the startup payload is missing, malformed, or fails validation.
class StartupDataError : public std::runtime_error {
public:
    explicit StartupDataError(const QString& message);
    const QString& message() const { return m_message; }

private:
    QString m_message;
};

/// playerConfig object (camelCase, our own contract). See docs/protocol.md §2.3.
struct PlayerConfig {
    QString embyServerUrl;
    QString embyUserId;
    QString accessToken;
    QString deviceId;
    /// Emby DeviceProfile the player sends with its own PlaybackInfo requests
    /// (episode / version switching). Empty when the shell did not provide one.
    QJsonObject deviceProfile;
    /// Alternative base URLs of the same server: `[{id, name, url}]`, main
    /// route (id "") first. Empty when the shell has only one address.
    QJsonArray serverRoutes;
    /// Route [embyServerUrl] belongs to ("" = main).
    QString selectedRouteId;
};

/// The startup payload handed to the player process.
///
/// [playbackData] keeps Emby's PascalCase fields verbatim (it is passed through
/// from the PlaybackInfo response), so we hold it as a raw QJsonObject and read
/// keys like "ItemId", "MediaSources", "PlaySessionId" directly.
struct StartupData {
    PlayerConfig config;
    QJsonObject playbackData;
    QJsonObject playbackOptions;

    // Convenience accessors into playbackData (PascalCase keys).
    QString itemId() const;
    QString mediaSourceId() const;
    QString playSessionId() const;
    qint64 startPositionTicks() const;
    QJsonArray mediaSources() const;
    /// Display title for the player's top bar ("Title" key; may be empty).
    QString title() const;
    /// Sibling episodes for the in-player playlist ("Episodes" key; may be
    /// empty). Emby BaseItemDto objects, PascalCase.
    QJsonArray episodes() const;
    /// Full BaseItemDto of the item being played ("Item" key; may be empty).
    QJsonObject item() const;

    /// Parse and validate a decrypted plaintext JSON string. Throws
    /// StartupDataError if playerConfig / playbackData are missing.
    static StartupData parse(const QString& plaintextJson);
};

/// Read one framed startup payload from the inherited stdin pipe.
/// Frame = [uint32 LE byte length][UTF-8 JSON]. Throws StartupDataError.
StartupData loadStartupDataFromStdin();

/// Pure helper for tests: validate + extract the JSON body from one frame.
/// Throws StartupDataError on a truncated, oversized or malformed frame.
QByteArray decodeStartupFrame(const QByteArray& raw);

} // namespace seal
