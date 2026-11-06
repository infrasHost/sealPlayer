#include "startup_data.h"

#include "payload_cipher.h"

#include <QFile>
#include <QJsonDocument>
#include <QJsonValue>
#include <QTextStream>

namespace seal {

StartupDataError::StartupDataError(const QString& message)
    : std::runtime_error(message.toStdString()), m_message(message) {}

QString StartupData::itemId() const {
    return playbackData.value(QStringLiteral("ItemId")).toString();
}

QString StartupData::mediaSourceId() const {
    return playbackData.value(QStringLiteral("MediaSourceId")).toString();
}

QString StartupData::playSessionId() const {
    return playbackData.value(QStringLiteral("PlaySessionId")).toString();
}

QString StartupData::title() const {
    return playbackData.value(QStringLiteral("Title")).toString();
}

qint64 StartupData::startPositionTicks() const {
    // Ticks can exceed 2^31, so read as double/variant and cast to qint64.
    const QJsonValue v = playbackData.value(QStringLiteral("StartPositionTicks"));
    if (v.isDouble()) {
        return static_cast<qint64>(v.toDouble());
    }
    return v.toVariant().toLongLong();
}

QJsonObject StartupData::item() const {
    return playbackData.value(QStringLiteral("Item")).toObject();
}

QJsonArray StartupData::episodes() const {
    return playbackData.value(QStringLiteral("Episodes")).toArray();
}

QJsonArray StartupData::mediaSources() const {
    return playbackData.value(QStringLiteral("MediaSources")).toArray();
}

StartupData StartupData::parse(const QString& plaintextJson) {
    QJsonParseError parseErr{};
    const QJsonDocument doc =
        QJsonDocument::fromJson(plaintextJson.toUtf8(), &parseErr);
    if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
        throw StartupDataError(
            QStringLiteral("Failed to parse playbackData JSON: %1")
                .arg(parseErr.errorString()));
    }
    const QJsonObject root = doc.object();

    const QJsonValue configVal = root.value(QStringLiteral("playerConfig"));
    const QJsonValue playbackVal = root.value(QStringLiteral("playbackData"));
    if (!configVal.isObject() || !playbackVal.isObject()) {
        throw StartupDataError(QStringLiteral(
            "Startup payload is missing playerConfig/playbackData objects."));
    }

    const QJsonObject configObj = configVal.toObject();
    StartupData out;
    out.config.embyServerUrl =
        configObj.value(QStringLiteral("embyServerUrl")).toString();
    out.config.embyUserId =
        configObj.value(QStringLiteral("embyUserId")).toString();
    out.config.accessToken =
        configObj.value(QStringLiteral("accessToken")).toString();
    out.config.deviceId =
        configObj.value(QStringLiteral("deviceId")).toString();
    out.config.deviceProfile =
        configObj.value(QStringLiteral("deviceProfile")).toObject();
    out.config.serverRoutes =
        configObj.value(QStringLiteral("serverRoutes")).toArray();
    out.config.selectedRouteId =
        configObj.value(QStringLiteral("selectedRouteId")).toString();
    out.playbackData = playbackVal.toObject();
    const QJsonValue optionsVal =
        root.value(QStringLiteral("playbackOptions"));
    if (optionsVal.isObject()) {
        out.playbackOptions = optionsVal.toObject();
    }

    if (out.config.embyServerUrl.isEmpty() ||
        out.config.accessToken.isEmpty()) {
        throw StartupDataError(
            QStringLiteral("playerConfig is missing embyServerUrl/accessToken."));
    }
    if (out.itemId().isEmpty()) {
        throw StartupDataError(
            QStringLiteral("playbackData is missing ItemId."));
    }

    return out;
}

StartupData loadStartupDataFromFile(const QString& filePath,
                                    const QString& deviceId,
                                    bool deleteAfterRead) {
    QFile file(filePath);
    if (!file.open(QIODevice::ReadOnly)) {
        throw StartupDataError(
            QStringLiteral("StartupDataHelper: Failed to open playbackData "
                           "file: %1")
                .arg(filePath));
    }
    const QByteArray envelope = file.readAll();
    file.close();

    PayloadCipher cipher;
    const QString plaintext = cipher.decryptFromEnvelope(envelope, deviceId);
    StartupData data = StartupData::parse(plaintext);

    // Cross-check: the deviceId used to derive the key should match the one
    // inside the payload. A mismatch (including an empty payload id, which
    // must not bypass the check) means the wrong key/device combination.
    if (data.config.deviceId.isEmpty() || data.config.deviceId != deviceId) {
        throw StartupDataError(QStringLiteral(
            "playerConfig deviceId does not match the provided deviceId."));
    }

    if (deleteAfterRead) {
        // Remove the payload only after decryption, parsing and the deviceId
        // cross-check all succeeded, so neither ciphertext nor the derived
        // plaintext lingers on disk. Failure is non-fatal but must be visible.
        if (!file.remove()) {
            QTextStream(stderr)
                << "StartupDataHelper: failed to remove playbackData file: "
                << filePath << '\n';
        }
    }
    return data;
}

} // namespace seal
