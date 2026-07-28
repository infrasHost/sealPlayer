#pragma once

// AES-256-CBC decryption of the startup payload written by the Flutter shell.
// Symmetric with the Dart side (app/lib/crypto/payload_cipher.dart).
//
// Contract (see docs/protocol.md §2):
//   - Key   = HKDF-SHA256(masterKey, salt=deviceId, info="sealPlayer-payload-v1"), 32 bytes.
//   - IV    = random 16 bytes, carried in the envelope.
//   - Cipher= AES-256-CBC with PKCS7 padding.
//   - File  = UTF-8 JSON {version:1, algorithm:"AES-256-CBC", iv:<b64>, data:<b64>}.
//
// SECURITY NOTE: the master key is a shared secret hardcoded in both processes.
// It only keeps the Emby accessToken / api_key off disk in plaintext; it is not
// resistant to reverse-engineering the binaries.

#include <QByteArray>
#include <QString>
#include <stdexcept>

namespace seal {

// Thrown when a payload cannot be parsed or decrypted. The message mirrors the
// Dart-side error strings where practical.
class PayloadCryptoError : public std::runtime_error {
public:
    explicit PayloadCryptoError(const QString& message);
    QString qmessage() const { return m_message; }

private:
    QString m_message;
};

class PayloadCipher {
public:
    PayloadCipher();
    explicit PayloadCipher(QByteArray masterKey);

    // Derive the 32-byte AES key for a device id via HKDF-SHA256.
    QByteArray deriveKey(const QString& deviceId) const;

    // Decrypt a UTF-8 JSON envelope (the payload file contents) for a device id.
    // Returns the plaintext JSON string. Throws PayloadCryptoError on any
    // validation or decryption failure.
    QString decryptFromEnvelope(const QByteArray& envelopeBytes,
                                const QString& deviceId) const;

    // Encrypt plaintext JSON into an envelope. Provided for round-trip testing
    // parity with the Dart side; the shell normally produces envelopes.
    QByteArray encryptToEnvelope(const QString& plaintextJson,
                                 const QString& deviceId) const;

private:
    QByteArray m_masterKey;
};

} // namespace seal
