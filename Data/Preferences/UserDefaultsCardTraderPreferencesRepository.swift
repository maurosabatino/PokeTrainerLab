import Foundation
import PokeTrainerLabDomain

/// UserDefaults-backed CardTrader preferences (opt-in, language,
/// condition). The JWT is deliberately not part of this value: it lives
/// in the Keychain via `KeychainCardTraderTokenStore`, so preferences
/// can be backed up or inspected without ever exposing the token.
final class UserDefaultsCardTraderPreferences:
    CardTraderPreferencesRepository, @unchecked Sendable {
    private enum Constants {
        static let key = "pokeTrainerLab.cardTrader.preferences"
        static let legacyKey = "pokeTrainerLab.cardTrader.preferences.v1"
    }

    private let userDefaults: UserDefaults
    private let lock = NSLock()

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    func load() -> CardTraderPreferences {
        lock.lock()
        defer { lock.unlock() }
        guard let data = userDefaults.data(forKey: Constants.key) ?? userDefaults.data(forKey: Constants.legacyKey),
              let preferences = try? JSONDecoder().decode(
                  CardTraderPreferences.self, from: data
              )
        else {
            // Missing or corrupted value reads as the safe default:
            // CardTrader off, Italian, Near Mint or better.
            return .disabled
        }
        return preferences
    }

    func save(_ preferences: CardTraderPreferences) {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        lock.lock()
        defer { lock.unlock() }
        userDefaults.set(data, forKey: Constants.key)
    }
}
