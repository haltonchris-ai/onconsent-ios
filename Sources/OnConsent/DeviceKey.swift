import Foundation
import CryptoKit
import Security
import LocalAuthentication

/// The customer's approval key: an Ed25519 key made on this phone and kept in the Keychain.
/// It never leaves the device and is not included in backups. Reading it asks for Face ID, Touch ID or the passcode
/// when `requireUserPresence` is true.
///
/// Honest note: the Secure Enclave cannot do Ed25519, so the key lives in the Keychain, not inside the chip.
public final class DeviceKeyStore {
    private let service: String
    private let requireUserPresence: Bool
    public init(service: String = "com.onconsent.sdk", requireUserPresence: Bool = true) {
        self.service = service
        self.requireUserPresence = requireUserPresence
    }

    private func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    public var deviceId: String? {
        get { read("deviceId", prompt: nil).flatMap { String(data: $0, encoding: .utf8) } }
    }
    func saveDeviceId(_ id: String) { write("deviceId", Data(id.utf8), protect: false) }

    public var publicKeyBase64: String? { read("publicKey", prompt: nil).flatMap { String(data: $0, encoding: .utf8) } }

    /// Makes a new key, replacing any old one. Returns the public half, base64.
    func createKey(seed: Data? = nil) throws -> String {
        let s = seed ?? Data((0..<32).map { _ in UInt8.random(in: 0...255) })
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation: s)
        let pub = key.publicKey.rawRepresentation.base64EncodedString()
        write("seed", s, protect: requireUserPresence)
        write("publicKey", Data(pub.utf8), protect: false)
        return pub
    }

    func sign(_ message: Data, prompt: String) throws -> String {
        guard let seed = read("seed", prompt: prompt) else { throw OnConsentError.noDeviceKey }
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation: seed)
        return try key.signature(for: message).base64EncodedString()
    }

    public func wipe() { for a in ["seed", "publicKey", "deviceId"] { SecItemDelete(query(a) as CFDictionary) } }

    private func write(_ account: String, _ data: Data, protect: Bool) {
        SecItemDelete(query(account) as CFDictionary)
        var q = query(account)
        q[kSecValueData as String] = data
        if protect, let ac = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil) {
            q[kSecAttrAccessControl as String] = ac
        } else {
            q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        }
        SecItemAdd(q as CFDictionary, nil)
    }

    private func read(_ account: String, prompt: String?) -> Data? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        if let prompt = prompt { let ctx = LAContext(); ctx.localizedReason = prompt; q[kSecUseAuthenticationContext as String] = ctx }
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }
}
