import Foundation

final class UserDefaultsExpansionViewPreferencesStore: ExpansionViewPreferencesStore {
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
        do {
            let data = try encoder.encode(preferences)
            userDefaults.set(data, forKey: Constants.key)
        } catch {
            userDefaults.removeObject(forKey: Constants.key)
        }
    }
}
