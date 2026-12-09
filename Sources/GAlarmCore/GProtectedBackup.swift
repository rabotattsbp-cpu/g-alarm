import Foundation

/// Portable, versioned AES-GCM envelope. Ciphertext is authenticated by the platform crypto adapter.
public struct GProtectedBackup: Codable, Equatable, Sendable {
    public static let maxBytes = 1_500_000 // historical v1 file ceiling
    // Base64 of the maximum plaintext plus the AES-GCM nonce and tag, with bounded JSON overhead.
    public static let maxFileBytes = 4 * ((GAlarmBackup.maxFileBytes + 28 + 2) / 3) + 1024
    public let version: Int
    public let algorithm: String
    public let sealed: Data
    public init(sealed: Data) throws {
        version = 1; algorithm = "AES-256-GCM"; self.sealed = sealed
        try validate()
    }
    public enum Failure: LocalizedError {
        case invalid, key
        public var errorDescription: String? {
            switch self {
            case .invalid: "Формат защищённой копии не поддерживается или повреждён."
            case .key: "Неверный ключ или повреждённая копия."
            }
        }
    }
    public func validate() throws {
        guard version == 1, algorithm == "AES-256-GCM", (29...GAlarmBackup.maxFileBytes+28).contains(sealed.count) else { throw Failure.invalid }
    }
    public static func keyBytes(_ text: String) throws -> Data {
        guard text.utf8.count <= 128,
              let bytes = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)), bytes.count == 32 else { throw Failure.key }
        return bytes
    }
    public func encode() throws -> Data {
        try validate()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.withoutEscapingSlashes]
        let bytes = try encoder.encode(self)
        guard bytes.count <= Self.maxFileBytes else { throw Failure.invalid }
        return bytes
    }
    public static func decode(_ bytes: Data) throws -> Self {
        guard bytes.count <= maxFileBytes else { throw Failure.invalid }
        let value = try JSONDecoder().decode(Self.self, from: bytes)
        try value.validate(); return value
    }
}
#if canImport(CryptoKit)
import CryptoKit

public enum GBackupCrypto {
    private static let aad = Data("GAlarmBackup/AES-256-GCM/v1".utf8)
    public static func newKey() -> String {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0).base64EncodedString() }
    }
    public static func seal(_ backup: GAlarmBackup, keyText: String) throws -> Data {
        let key = SymmetricKey(data: try GProtectedBackup.keyBytes(keyText))
        let box = try AES.GCM.seal(backup.encode(), using: key, authenticating: aad)
        guard let combined = box.combined else { throw GProtectedBackup.Failure.invalid }
        return try GProtectedBackup(sealed: combined).encode()
    }
    public static func open(_ bytes: Data, keyText: String) throws -> GAlarmBackup {
        let envelope = try GProtectedBackup.decode(bytes)
        let key = SymmetricKey(data: try GProtectedBackup.keyBytes(keyText))
        let clear: Data
        do {
            clear = try AES.GCM.open(AES.GCM.SealedBox(combined: envelope.sealed), using: key, authenticating: aad)
        } catch { throw GProtectedBackup.Failure.key }
        return try GAlarmBackup.decode(clear)
    }
}
#endif
