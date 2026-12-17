import Foundation
import PokeTrainerLabDomain

/// UserDefaults-backed `BanListRepository`: one small validated document,
/// stored as JSON. A corrupted stored value reads as "nothing imported"
/// (empty ban lists) rather than crashing legality checks; the Settings
/// section then shows the not-imported state and the user can re-import.
final class UserDefaultsBanListRepository: BanListRepository, @unchecked Sendable {
    private enum Constants {
        static let key = "pokeTrainerLab.banList"
    }

    private let userDefaults: UserDefaults
    private let lock = NSLock()

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    func load() -> StoredBanList? {
        lock.lock()
        defer { lock.unlock() }
        guard let data = userDefaults.data(forKey: Constants.key) else { return nil }
        return try? JSONDecoder().decode(StoredBanList.self, from: data)
    }

    func save(_ document: BanListDocument, importedAt: Date) throws {
        let data = try JSONEncoder().encode(
            StoredBanList(document: document, importedAt: importedAt)
        )
        lock.lock()
        defer { lock.unlock() }
        userDefaults.set(data, forKey: Constants.key)
    }

    func remove() {
        lock.lock()
        defer { lock.unlock() }
        userDefaults.removeObject(forKey: Constants.key)
    }
}
