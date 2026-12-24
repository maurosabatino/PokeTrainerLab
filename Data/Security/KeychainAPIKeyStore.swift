import Foundation
import PokeTrainerLabDomain
import Security

/// Keychain storage for the user's AI provider key.
///
/// - Generic-password item, service = bundle-scoped, account = provider.
/// - `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`: usable after the
///   first unlock, never leaves this device (no iCloud Keychain sync, no
///   backup migration), matching "the key is the user's, on this phone".
/// - The key is never written to UserDefaults, files, logs, backups, or
///   the iCloud sync payload; removing it here removes the only copy.
final class KeychainAPIKeyStore: APIKeyStoring, @unchecked Sendable {
    private let service: String

    init(service: String = "com.maurosabatino.poketrainerlab.ai-coaching") {
        self.service = service
    }

    func loadAPIKey(for kind: AICoachingProviderKind) throws -> String? {
        try loadSecret(account: kind.rawValue)
    }

    /// Account-based secret access, shared with the CardTrader token
    /// store (its own service namespace, same Keychain guarantees).
    func loadSecret(account: String) throws -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data,
              let key = String(data: data, encoding: .utf8), !key.isEmpty
        else {
            throw KeychainAPIKeyStoreError(status: status)
        }
        return key
    }

    func saveAPIKey(_ apiKey: String, for kind: AICoachingProviderKind) throws {
        try saveSecret(apiKey, account: kind.rawValue)
    }

    func saveSecret(_ secret: String, account: String) throws {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        // Real keys/tokens are far below this; refuse to persist a
        // mega-paste that would later ride in a request header whole.
        guard !trimmed.isEmpty, trimmed.count <= 4_096 else {
            throw AICoachingError.notConfigured
        }
        // Update in place first: delete-then-add would lose the only copy
        // of the key if the add failed after the delete succeeded.
        let update: [String: Any] = [
            kSecValueData as String: Data(trimmed.utf8),
            kSecAttrAccessible as String:
                kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(
            baseQuery(account: account) as CFDictionary, update as CFDictionary
        )
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else {
            throw KeychainAPIKeyStoreError(status: updateStatus)
        }
        var attributes = baseQuery(account: account)
        attributes[kSecValueData as String] = Data(trimmed.utf8)
        attributes[kSecAttrAccessible as String] =
            kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainAPIKeyStoreError(status: status)
        }
    }

    func removeAPIKey(for kind: AICoachingProviderKind) throws {
        try removeSecret(account: kind.rawValue)
    }

    func removeSecret(account: String) throws {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainAPIKeyStoreError(status: status)
        }
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

/// Keychain failure carrying only the OSStatus: never the key material.
struct KeychainAPIKeyStoreError: Error, Equatable {
    let status: OSStatus
}
