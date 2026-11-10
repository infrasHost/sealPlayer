#include "startup_data.h"

#include <QJsonDocument>
#include <QJsonValue>
#include <QtEndian>

#include <cstdio>

#ifdef Q_OS_WIN
#include <fcntl.h>
#include <io.h>
#endif

namespace seal {

namespace {

// The startup frame body is capped at 8 MiB. The loader checks the length
// before allocating; decodeStartupFrame() repeats the check for direct calls
// from the contract tests.
constexpr quint32 kMaxFrameBody = 8u * 1024u * 1024u;

// Read exactly `count` bytes from the inherited stdin pipe into `dst`.
// fread() on a pipe may return a short read, so loop until full or EOF/error.
// Returns the number of bytes actually obtained.
size_t readStdinExact(unsigned char* dst, size_t count) {
    size_t total = 0;
    while (total < count) {
        const size_t n = std::fread(dst + total, 1, count - total, stdin);
        total += n;
        if (n == 0) {
            break; // EOF or error; caller inspects ferror()/feof().
        }
    }
    return total;
}

} // namespace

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

QByteArray decodeStartupFrame(const QByteArray& raw) {
    if (raw.size() < 4) {
        throw StartupDataError(QStringLiteral(
            "Startup frame is shorter than the 4-byte length header."));
    }
    const quint32 len = qFromLittleEndian<quint32>(raw.constData());
    if (len == 0 || len > kMaxFrameBody) {
        throw StartupDataError(
            QStringLiteral(
                "Startup frame length %1 is out of range (1..%2 bytes).")
                .arg(len)
                .arg(kMaxFrameBody));
    }
    if (raw.size() != 4 + static_cast<int>(len)) {
        throw StartupDataError(
            QStringLiteral(
                "Startup frame declares %1 body bytes but received %2.")
                .arg(len)
                .arg(raw.size() - 4));
    }

    const QByteArray body = raw.mid(4);
    QJsonParseError parseErr{};
    const QJsonDocument doc = QJsonDocument::fromJson(body, &parseErr);
    if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
        throw StartupDataError(
            QStringLiteral("Startup frame body is not a valid JSON object: %1")
                .arg(parseErr.errorString()));
    }
    const QJsonObject root = doc.object();
    if (!root.value(QStringLiteral("playerConfig")).isObject() ||
        !root.value(QStringLiteral("playbackData")).isObject()) {
        throw StartupDataError(QStringLiteral(
            "Startup frame is missing playerConfig/playbackData objects."));
    }
    // Frame-level validation only (UTF-8 / JSON object / required keys).
    // StartupData::parse() owns the payload validation and is frozen.
    return body;
}

StartupData loadStartupDataFromStdin() {
#ifdef Q_OS_WIN
    // Windows' default text mode translates CRLF and treats 0x1A (^Z) as EOF,
    // which truncates a binary frame (e.g. a length byte of 0x1A). Switch the
    // inherited stdin pipe to binary BEFORE any read.
    if (_setmode(_fileno(stdin), _O_BINARY) == -1) {
        throw StartupDataError(QStringLiteral(
            "Failed to switch stdin to binary mode (_setmode)."));
    }
#endif

    unsigned char header[4] = {};
    const size_t headerRead = readStdinExact(header, 4);
    if (headerRead == 0) {
        throw StartupDataError(QStringLiteral(
            "stdin closed before frame header (no startup payload)."));
    }
    if (headerRead < 4) {
        if (std::ferror(stdin)) {
            throw StartupDataError(
                QStringLiteral("read error on length header."));
        }
        throw StartupDataError(
            QStringLiteral("short read on length header: got %1 of 4 bytes.")
                .arg(headerRead));
    }

    const quint32 len = qFromLittleEndian<quint32>(header);
    if (len == 0 || len > kMaxFrameBody) {
        throw StartupDataError(
            QStringLiteral(
                "Startup frame length %1 is out of range (1..%2 bytes).")
                .arg(len)
                .arg(kMaxFrameBody));
    }

    QByteArray raw(reinterpret_cast<const char*>(header), 4);
    const int bodySize = static_cast<int>(len);
    raw.resize(4 + bodySize);
    unsigned char* body = reinterpret_cast<unsigned char*>(raw.data() + 4);
    const size_t bodyRead =
        readStdinExact(body, static_cast<size_t>(bodySize));
    if (bodyRead < static_cast<size_t>(bodySize)) {
        if (std::ferror(stdin)) {
            throw StartupDataError(QStringLiteral("read error on frame body."));
        }
        throw StartupDataError(
            QStringLiteral("short read on frame body: got %1 of %2 bytes.")
                .arg(bodyRead)
                .arg(bodySize));
    }

    const QByteArray bodyBytes = decodeStartupFrame(raw);
    const QString plaintext = QString::fromUtf8(bodyBytes);
    StartupData data = StartupData::parse(plaintext);
    // deviceId used to be the HKDF salt cross-checked against the payload. It
    // is now a plain Emby DeviceId field: keep a presence check here (NOT in
    // StartupData::parse, whose signature/validation is frozen for CTest) as
    // the replacement for that cross-check.
    if (data.config.deviceId.isEmpty()) {
        throw StartupDataError(
            QStringLiteral("playerConfig.deviceId must not be empty."));
    }
    return data;
}

} // namespace seal
