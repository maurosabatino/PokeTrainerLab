import Foundation
import GRDB
import PokeTrainerLabDomain

public extension Notification.Name {
    static let userDataLocalArchiveChanged = Notification.Name("PTL.userData.localArchiveChanged")
    static let userDataSyncStatusChanged = Notification.Name("PTL.userData.syncStatusChanged")
    static let userDataSyncDidApply = Notification.Name("PTL.userData.syncDidApply")
    static let userDataRemoteHint = Notification.Name("PTL.userData.remoteHint")
}

public protocol UserDataRemoteChangeMonitor: Sendable {
    func hasChanges(boundAccount: String?) async throws -> Bool
}

/// One foreground driver per composition root. Change callbacks only enqueue
/// work; they never run CloudKit from a SQLite writer or a SwiftUI action.
public struct AutomaticUserDataSync: Sendable {
    private let engine: any UserDataSyncEngine
    private let database: AppDatabase
    private let monitor: any UserDataRemoteChangeMonitor
    private let pollInterval: Duration
    private let debounce: Duration
    private let logger: AppLogger?

    public init(
        engine: any UserDataSyncEngine, database: AppDatabase,
        monitor: any UserDataRemoteChangeMonitor = CloudKitUserDataChangeMonitor(),
        pollInterval: Duration = .seconds(15), debounce: Duration = .seconds(1),
        logger: AppLogger? = nil
    ) {
        self.engine = engine
        self.database = database
        self.monitor = monitor
        self.pollInterval = pollInterval
        self.debounce = debounce
        self.logger = logger
    }

    public func run() async {
        let (events, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let pending = SyncWakeups()
        let signal: @Sendable () -> Void = {
            pending.markDirty()
            continuation.yield(())
        }
        let center = NotificationCenter.default
        let archives = center.addObserver(forName: .userDataLocalArchiveChanged, object: nil, queue: nil) { _ in signal() }
        let remote = center.addObserver(forName: .userDataRemoteHint, object: nil, queue: nil) { _ in signal() }
        let observation = DatabaseRegionObservation(tracking: CardOwnershipRecord.all())
            .start(in: database.dbWriter, onError: { error in
                logger?.error("Ownership sync observation failed: \(error)")
            }, onChange: { _ in signal() })
        let timer = Task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: pollInterval) } catch { break }
                continuation.yield(())
            }
        }
        defer {
            continuation.finish()
            timer.cancel()
            observation.cancel()
            center.removeObserver(archives)
            center.removeObserver(remote)
        }

        // Initial activation always reconciles, even after offline edits.
        signal()
        await consume(events, pending: pending)
    }

    private func consume(_ events: AsyncStream<Void>, pending: SyncWakeups) async {
        var schedule = SyncSchedule()
        let clock = ContinuousClock()
        for await _ in events {
            guard !Task.isCancelled else { break }
            guard await engine.isEnabled() else {
                pending.takeDirty()
                schedule = SyncSchedule()
                continue
            }
            guard schedule.canAttempt(at: clock.now) else { continue }
            let dirty = pending.takeDirty()
            if dirty {
                do { try await Task.sleep(for: debounce) } catch { break }
                pending.takeDirty() // coalesce committed changes BEFORE starting the pass
            }
            let shouldSync = await shouldReconcile(dirty: dirty, schedule: schedule, now: clock.now)
            guard shouldSync, !Task.isCancelled else { continue }
            let status = await engine.syncNow()
            schedule.record(status, at: clock.now)
        }
    }

    private func shouldReconcile(dirty: Bool, schedule: SyncSchedule, now: ContinuousClock.Instant) async -> Bool {
        if dirty || schedule.requiresFullSync(at: now) { return true }
        do {
            let account = await engine.boundAccountIdentity()
            return try await monitor.hasChanges(boundAccount: account)
        } catch {
            logger?.warning("iCloud change check failed: \(error)")
            // Surface errors through the guarded engine; a failed probe is
            // never evidence of an empty cloud.
            return true
        }
    }
}

/// Pure timing policy: a failed/overlapping pass is retried with bounded
/// backoff, and regular full reconciliation catches out-of-band edits.
struct SyncSchedule {
    private var retry = false
    private var failureCount = 0
    private var nextRetry: ContinuousClock.Instant?
    private var lastFullSync: ContinuousClock.Instant?

    func canAttempt(at now: ContinuousClock.Instant) -> Bool {
        nextRetry.map { now >= $0 } ?? true
    }

    func requiresFullSync(at now: ContinuousClock.Instant) -> Bool {
        retry || (lastFullSync.map { $0.duration(to: now) >= .seconds(300) } ?? true)
    }

    mutating func record(_ status: UserDataSyncStatus, at now: ContinuousClock.Instant) {
        switch status {
        case .idle:
            lastFullSync = now
            retry = false
            failureCount = 0
            nextRetry = nil
        case .off:
            self = SyncSchedule()
        default:
            retry = true
            failureCount = min(failureCount + 1, 4)
            let delay = 15 * (1 << (failureCount - 1))
            nextRetry = now.advanced(by: .seconds(delay))
        }
    }
}

/// The stream is coalesced, but a timer wake must never erase a pending edit.
/// A change during a sync pass remains dirty for the next pass.
final class SyncWakeups: @unchecked Sendable {
    private let lock = NSLock()
    private var dirty = false

    func markDirty() {
        lock.lock()
        dirty = true
        lock.unlock()
    }

    @discardableResult
    func takeDirty() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let result = dirty
        dirty = false
        return result
    }
}
