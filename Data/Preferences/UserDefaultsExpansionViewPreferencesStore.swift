import Foundation

final class ExpansionViewPrefsStore: ExpansionViewPreferencesStore {
    private enum Constants {
        static let key = "pokeTrainerLab.expansionViewPreferences"
    }

    private let userDefaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(
        userDefaults: UserDefaults = .standard
    ) {
        self.userDefaults = userDefaults
        encoder = JSONEncoder()
        decoder = JSONDecoder()
    }

    func load() -> ExpansionViewPreferences {
        guard let data = userDefaults.data(forKey: Constants.key) else {
            return .default
        }

        do {
            return try decoder.decode(
                ExpansionViewPreferences.self,
                from: data
            )
        } catch {
            return .default
        }
    }

    func save(_ preferences: ExpansionViewPreferences) {
        // A no-op preference write still posts a UserDefaults change and can
        // invalidate unrelated @AppStorage consumers during navigation.
        guard load() != preferences else { return }
        do {
            let data = try encoder.encode(preferences)
            userDefaults.set(data, forKey: Constants.key)
        } catch {
            userDefaults.removeObject(forKey: Constants.key)
        }
    }
}
