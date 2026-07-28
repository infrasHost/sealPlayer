#include "payload_cipher.h"

#include <QJsonDocument>
#include <QJsonObject>

#include <openssl/evp.h>
#include <openssl/kdf.h>
#include <openssl/rand.h>

#include <array>

namespace seal {

namespace {

// Wire constants — must match the Dart reader exactly.
constexpr int kPayloadVersion = 1;
constexpr const char* kPayloadAlgorithm = "AES-256-CBC";
constexpr const char* kHkdfInfo = "sealPlayer-payload-v1";

// Shared 32-byte master key. Byte-identical with kMasterKey in the Dart side
// (app/lib/crypto/payload_cipher.dart). Replace with your own before shipping.
const std::array<unsigned char, 32> kMasterKey = {
    0x8f, 0x2a, 0xd4, 0x1c, 0x63, 0x9b, 0x77, 0xe0,
    0x11, 0xa5, 0x4e, 0xbc, 0x30, 0xf8, 0x69, 0x2d,
    0x5c, 0x87, 0x0b, 0xe3, 0x49, 0xd1, 0xaa, 0x76,
    0x18, 0x3f, 0xc4, 0x92, 0x6e, 0x05, 0xb7, 0x51,
};

} // namespace

PayloadCryptoError::PayloadCryptoError(const QString& message)
    : std::runtime_error(message.toStdString()), m_message(message) {}

PayloadCipher::PayloadCipher()
    : m_masterKey(reinterpret_cast<const char*>(kMasterKey.data()),
                  static_cast<int>(kMasterKey.size())) {}

PayloadCipher::PayloadCipher(QByteArray masterKey)
    : m_masterKey(std::move(masterKey)) {}

QByteArray PayloadCipher::deriveKey(const QString& deviceId) const {
    const QByteArray salt = deviceId.toUtf8();
    const QByteArray info = QByteArray(kHkdfInfo);

    EVP_PKEY_CTX* ctx = EVP_PKEY_CTX_new_id(EVP_PKEY_HKDF, nullptr);
    if (ctx == nullptr) {
        throw PayloadCryptoError(QStringLiteral("key derivation failed (ctx)"));
    }

    QByteArray out(32, Qt::Uninitialized);
    size_t outLen = 32;
    bool ok = EVP_PKEY_derive_init(ctx) > 0 &&
              EVP_PKEY_CTX_set_hkdf_md(ctx, EVP_sha256()) > 0 &&
              EVP_PKEY_CTX_set1_hkdf_salt(
                  ctx, reinterpret_cast<const unsigned char*>(salt.constData()),
                  salt.size()) > 0 &&
              EVP_PKEY_CTX_set1_hkdf_key(
                  ctx,
                  reinterpret_cast<const unsigned char*>(m_masterKey.constData()),
                  m_masterKey.size()) > 0 &&
              EVP_PKEY_CTX_add1_hkdf_info(
                  ctx, reinterpret_cast<const unsigned char*>(info.constData()),
                  info.size()) > 0 &&
              EVP_PKEY_derive(
                  ctx, reinterpret_cast<unsigned char*>(out.data()), &outLen) > 0;

    EVP_PKEY_CTX_free(ctx);
    if (!ok || outLen != 32) {
        throw PayloadCryptoError(QStringLiteral("key derivation failed"));
    }
    return out;
}

namespace {

// Run AES-256-CBC with PKCS7 padding via OpenSSL EVP. Throws on failure.
QByteArray runAesCbc(bool encrypt, const QByteArray& key, const QByteArray& iv,
                     const QByteArray& input) {
    EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new();
    if (ctx == nullptr) {
        throw PayloadCryptoError(
            QStringLiteral("Failed to initialize decryption context."));
    }

    const auto cleanup = [&]() { EVP_CIPHER_CTX_free(ctx); };

    if (EVP_CipherInit_ex(ctx, EVP_aes_256_cbc(), nullptr,
                          reinterpret_cast<const unsigned char*>(key.constData()),
                          reinterpret_cast<const unsigned char*>(iv.constData()),
                          encrypt ? 1 : 0) != 1) {
        cleanup();
        throw PayloadCryptoError(
            QStringLiteral("Failed to initialize AES cipher."));
    }

    // EVP applies PKCS7 padding by default; keep it on so we match the Dart
    // side's manual PKCS7.
    QByteArray out(input.size() + EVP_MAX_BLOCK_LENGTH, Qt::Uninitialized);
    int outLen = 0;
    if (EVP_CipherUpdate(
            ctx, reinterpret_cast<unsigned char*>(out.data()), &outLen,
            reinterpret_cast<const unsigned char*>(input.constData()),
            input.size()) != 1) {
        cleanup();
        throw PayloadCryptoError(QStringLiteral("Failed AES update."));
    }

    int finalLen = 0;
    if (EVP_CipherFinal_ex(
            ctx, reinterpret_cast<unsigned char*>(out.data()) + outLen,
            &finalLen) != 1) {
        cleanup();
        throw PayloadCryptoError(QStringLiteral("Failed to finalize AES."));
    }

    cleanup();
    out.resize(outLen + finalLen);
    return out;
}

} // namespace

QString PayloadCipher::decryptFromEnvelope(const QByteArray& envelopeBytes,
                                           const QString& deviceId) const {
    QJsonParseError parseErr{};
    const QJsonDocument doc =
        QJsonDocument::fromJson(envelopeBytes, &parseErr);
    if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
        throw PayloadCryptoError(
            QStringLiteral("envelope is not valid UTF-8 JSON"));
    }
    const QJsonObject env = doc.object();

    if (env.value(QStringLiteral("version")).toInt(-1) != kPayloadVersion) {
        throw PayloadCryptoError(
            QStringLiteral("Unsupported encrypted playbackData version."));
    }
    if (env.value(QStringLiteral("algorithm")).toString() !=
        QString::fromUtf8(kPayloadAlgorithm)) {
        throw PayloadCryptoError(
            QStringLiteral("Unsupported encrypted playbackData algorithm."));
    }

    const QJsonValue ivVal = env.value(QStringLiteral("iv"));
    const QJsonValue dataVal = env.value(QStringLiteral("data"));
    if (!ivVal.isString() || !dataVal.isString()) {
        throw PayloadCryptoError(
            QStringLiteral("Encrypted playbackData is missing iv/data fields."));
    }

    const QByteArray iv =
        QByteArray::fromBase64(ivVal.toString().toUtf8());
    if (iv.size() != 16) {
        throw PayloadCryptoError(
            QStringLiteral("Encrypted playbackData has an invalid IV length."));
    }
    const QByteArray data =
        QByteArray::fromBase64(dataVal.toString().toUtf8());
    if (data.isEmpty() || (data.size() % 16) != 0) {
        throw PayloadCryptoError(
            QStringLiteral("Encrypted playbackData base64 decoding failed."));
    }

    const QByteArray key = deriveKey(deviceId);
    QByteArray plain;
    try {
        plain = runAesCbc(/*encrypt=*/false, key, iv, data);
    } catch (const PayloadCryptoError&) {
        throw PayloadCryptoError(
            QStringLiteral("Failed to decrypt playbackData payload."));
    }
    return QString::fromUtf8(plain);
}

QByteArray PayloadCipher::encryptToEnvelope(const QString& plaintextJson,
                                            const QString& deviceId) const {
    const QByteArray key = deriveKey(deviceId);

    QByteArray iv(16, Qt::Uninitialized);
    if (RAND_bytes(reinterpret_cast<unsigned char*>(iv.data()), iv.size()) !=
        1) {
        throw PayloadCryptoError(QStringLiteral("failed to generate IV"));
    }

    const QByteArray cipher =
        runAesCbc(/*encrypt=*/true, key, iv, plaintextJson.toUtf8());

    QJsonObject env;
    env[QStringLiteral("version")] = kPayloadVersion;
    env[QStringLiteral("algorithm")] = QString::fromUtf8(kPayloadAlgorithm);
    env[QStringLiteral("iv")] = QString::fromUtf8(iv.toBase64());
    env[QStringLiteral("data")] = QString::fromUtf8(cipher.toBase64());
    return QJsonDocument(env).toJson(QJsonDocument::Compact);
}

} // namespace seal
