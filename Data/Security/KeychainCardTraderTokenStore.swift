import Foundation
import PokeTrainerLabDomain

/// Keychain storage for the user's own CardTrader JWT, in its own
/// service namespace so it can be removed independently of the AI key.
/// Same guarantees as `KeychainAPIKeyStore`: this-device-only, never in
/// UserDefaults, files, logs, backups, exports, or the iCloud payload.
final class KeychainCardTraderTokenStore: CardTraderTokenStoring, @unchecked Sendable {
    private let store: KeychainAPIKeyStore
    private static let account = "cardtrader-jwt"
    private static let legacyAccount = "cardtrader"

    init(
        store: KeychainAPIKeyStore = KeychainAPIKeyStore(
            service: "com.maurosabatino.poketrainerlab.cardtrader"
        )
    ) {
        self.store = store
    }

    func loadToken() throws -> String? {
        try store.loadSecret(account: Self.account) ?? store.loadSecret(account: Self.legacyAccount)
    }

    func saveToken(_ token: String) throws {
        try store.saveSecret(token, account: Self.account)
    }

    func removeToken() throws {
        try store.removeSecret(account: Self.legacyAccount)
        try store.removeSecret(account: Self.account)
    }
}
