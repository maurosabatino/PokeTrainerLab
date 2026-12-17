import Foundation
import PokeTrainerLabDomain

/// UserDefaults-backed coaching preferences (opt-in + model ID only).
/// The API key is deliberately not part of this value: it lives in the
/// Keychain via `KeychainAPIKeyStore`, so preferences can be backed up
/// or inspected without ever exposing the key.
final class UserDefaultsAICoachingPreferencesRepository:
    AICoachingPreferencesRepository, @unchecked Sendable {
    private enum Constants {
        static let key = "pokeTrainerLab.aiCoaching.preferences"
    }

    private let userDefaults: UserDefaults
    private let lock = NSLock()

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    func load() -> AICoachingPreferences {
        lock.lock()
        defer { lock.unlock() }
        guard let data = userDefaults.data(forKey: Constants.key),
              let preferences = try? JSONDecoder().decode(
                  AICoachingPreferences.self, from: data
              )
        else {
            // Missing or corrupted value reads as the safe default:
            // coaching off, default free-tier model.
            return .disabled
        }
        return preferences
    }

    func save(_ preferences: AICoachingPreferences) {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        lock.lock()
        defer { lock.unlock() }
        userDefaults.set(data, forKey: Constants.key)
    }
}
