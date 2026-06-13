import Foundation

protocol SyncStateRepository {
    var isSyncCompleted: Bool { get }
    var syncedVersion: Int? { get }
    func markSyncCompleted(version: Int)
    func resetSync()
}
