import Foundation

final class UserDefaultsUserProfileRepository: UserProfileRepository {
    private enum Constants {
        static let key = "pokeTrainerLab.userProfile"
    }

    private let userDefaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        encoder = JSONEncoder()
        decoder = JSONDecoder()
    }

    func load() -> UserProfile {
        guard let data = userDefaults.data(forKey: Constants.key) else {
            return .default
        }

        do {
            return try decoder.decode(UserProfile.self, from: data)
        } catch {
            return .default
        }
    }

    func save(_ profile: UserProfile) {
        do {
            let data = try encoder.encode(profile)
            userDefaults.set(data, forKey: Constants.key)
        } catch {
            userDefaults.removeObject(forKey: Constants.key)
        }
    }
}
