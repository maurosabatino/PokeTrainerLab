import Foundation
import PokeTrainerLabDomain

/// UserDefaults-backed marketplace visibility preferences. Contains
/// no token and no prices; a missing or corrupted value reads as the
/// default (both marketplaces enabled, CardTrader primary).
final class UserDefaultsMarketplacePreferencesRepository:
    MarketplacePreferencesRepository, @unchecked Sendable {
    private enum Constants {
        static let key = "pokeTrainerLab.marketplace.preferences"
    }

    private let userDefaults: UserDefaults
    private let lock = NSLock()

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    func load() -> MarketplacePreferences {
        lock.lock()
        defer { lock.unlock() }
        guard let data = userDefaults.data(forKey: Constants.key),
              let preferences = try? JSONDecoder().decode(
                  MarketplacePreferences.self, from: data
              )
        else {
            return .default
        }
        return preferences
    }

    func save(_ preferences: MarketplacePreferences) {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        lock.lock()
        defer { lock.unlock() }
        userDefaults.set(data, forKey: Constants.key)
    }
}
