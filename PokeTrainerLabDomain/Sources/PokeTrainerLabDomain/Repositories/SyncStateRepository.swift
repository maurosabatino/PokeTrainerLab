import Foundation

public protocol SyncStateRepository: Sendable {
    var isSyncCompleted: Bool { get }
    var syncedVersion: Int? { get }
    func markSyncCompleted(version: Int)
    func resetSync()
}
