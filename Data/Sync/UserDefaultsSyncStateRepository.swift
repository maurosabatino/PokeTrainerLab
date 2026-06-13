import Foundation

struct UserDefaultsSyncStateRepository: SyncStateRepository {
    private let defaults: UserDefaults
    private let completedKey = "db_sync_completed"
    private let versionKey = "db_sync_version"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isSyncCompleted: Bool {
        defaults.bool(forKey: completedKey)
    }

    var syncedVersion: Int? {
        defaults.object(forKey: versionKey) as? Int
    }

    func markSyncCompleted(version: Int) {
        defaults.set(true, forKey: completedKey)
        defaults.set(version, forKey: versionKey)
    }

    func resetSync() {
        defaults.removeObject(forKey: completedKey)
        defaults.removeObject(forKey: versionKey)
    }
}
