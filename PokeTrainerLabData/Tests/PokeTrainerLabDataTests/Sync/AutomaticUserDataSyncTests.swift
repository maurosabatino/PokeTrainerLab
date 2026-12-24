import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized, .timeLimit(.minutes(1)))
struct AutomaticUserDataSyncTests {
    @Test func coalescingNeverLosesDirtyFlag() {
        let pending = SyncWakeups()
        #expect(!pending.takeDirty())
        pending.markDirty()
        pending.markDirty()
        #expect(pending.takeDirty())
        #expect(!pending.takeDirty())
        pending.markDirty()
        #expect(pending.takeDirty())
    }

    @Test func failedPassBacksOffAndSuccessfulPassClearsRetry() {
        let now = ContinuousClock().now
        var policy = SyncSchedule()
        #expect(policy.requiresFullSync(at: now))
        policy.record(.failed(message: "offline"), at: now)
        #expect(!policy.canAttempt(at: now))
        #expect(policy.canAttempt(at: now.advanced(by: .seconds(15))))
        policy.record(.idle(lastSyncAt: nil), at: now)
        #expect(policy.canAttempt(at: now))
        #expect(!policy.requiresFullSync(at: now))
        #expect(policy.requiresFullSync(at: now.advanced(by: .seconds(300))))
    }

    @Test func committedOwnershipChangesTriggerFollowupWithoutWaitingForPoll() async throws {
        let database = try AppDatabase.inMemory()
        let engine = RecordingEngine()
        let monitor = RecordingMonitor()
        let driver = AutomaticUserDataSync(engine: engine, database: database, monitor: monitor,
                                           pollInterval: .seconds(3600), debounce: .zero)
        let task = Task { await driver.run() }
        defer { task.cancel() }
        var events = engine.passes.makeAsyncIterator()
        #expect(await events.next() == 1)
        try await database.cardOwnershipRepository.save(.init(variantID: "test", copiesCount: 1))
        #expect(await events.next() == 2)
        try await database.cardOwnershipRepository.deleteOwnership(for: "test")
        #expect(await events.next() == 3)
        #expect(await monitor.checks == 0)
    }

    @Test func editDuringInFlightPassIsNotDropped() async throws {
        let database = try AppDatabase.inMemory()
        let engine = RecordingEngine(holdFirst: true)
        let driver = AutomaticUserDataSync(engine: engine, database: database, monitor: RecordingMonitor(),
                                           pollInterval: .seconds(3600), debounce: .zero)
        let task = Task { await driver.run() }
        defer { task.cancel() }
        var events = engine.passes.makeAsyncIterator()
        #expect(await events.next() == 1)
        try await database.cardOwnershipRepository.save(.init(variantID: "test", copiesCount: 2))
        await engine.releaseFirst()
        #expect(await events.next() == 2)
    }

    @Test func offDoesNotTouchProviderEvenOnRemoteHint() async throws {
        let database = try AppDatabase.inMemory()
        let engine = RecordingEngine(enabled: false)
        let monitor = RecordingMonitor()
        let driver = AutomaticUserDataSync(engine: engine, database: database, monitor: monitor,
                                           pollInterval: .seconds(3600), debounce: .zero)
        let task = Task { await driver.run() }
        defer { task.cancel() }
        var checks = engine.enabledChecks.makeAsyncIterator()
        _ = await checks.next()
        NotificationCenter.default.post(name: .userDataRemoteHint, object: nil)
        _ = await checks.next()
        #expect(await engine.callCount == 0)
        #expect(await monitor.checks == 0)
    }

    @Test func incrementalRemoteChangeTriggersSync() async throws {
        let database = try AppDatabase.inMemory()
        let engine = RecordingEngine()
        let monitor = RecordingMonitor(change: true)
        let driver = AutomaticUserDataSync(engine: engine, database: database, monitor: monitor,
                                           pollInterval: .milliseconds(20), debounce: .zero)
        let task = Task { await driver.run() }
        defer { task.cancel() }
        var events = engine.passes.makeAsyncIterator()
        #expect(await events.next() == 1)
        #expect(await events.next() == 2)
        #expect(await monitor.checks >= 1)
        task.cancel()
        await task.value
    }

    @Test func remoteHintTriggersSyncWithoutWaitingForPoll() async throws {
        let database = try AppDatabase.inMemory()
        let engine = RecordingEngine()
        let driver = AutomaticUserDataSync(engine: engine, database: database, monitor: RecordingMonitor(),
                                           pollInterval: .seconds(3600), debounce: .zero)
        let task = Task { await driver.run() }
        defer { task.cancel() }
        var events = engine.passes.makeAsyncIterator()
        #expect(await events.next() == 1)
        NotificationCenter.default.post(name: .userDataRemoteHint, object: nil)
        #expect(await events.next() == 2)
    }
}

private actor RecordingMonitor: UserDataRemoteChangeMonitor {
    private(set) var checks = 0
    private var change: Bool

    init(change: Bool = false) { self.change = change }

    func hasChanges(boundAccount: String?) async throws -> Bool {
        checks += 1
        defer { change = false }
        return change
    }
}

private actor RecordingEngine: UserDataSyncEngine {
    nonisolated let passes: AsyncStream<Int>
    nonisolated let enabledChecks: AsyncStream<Bool>
    private let passContinuation: AsyncStream<Int>.Continuation
    private let enabledContinuation: AsyncStream<Bool>.Continuation
    private var enabled: Bool
    private var holdFirst: Bool
    private var firstGate: CheckedContinuation<Void, Never>?
    private(set) var callCount = 0

    init(enabled: Bool = true, holdFirst: Bool = false) {
        (passes, passContinuation) = AsyncStream.makeStream()
        (enabledChecks, enabledContinuation) = AsyncStream.makeStream()
        self.enabled = enabled
        self.holdFirst = holdFirst
    }

    func status() async -> UserDataSyncStatus { enabled ? .idle(lastSyncAt: nil) : .off }
    func isEnabled() async -> Bool {
        enabledContinuation.yield(enabled)
        return enabled
    }
    func setEnabled(_ enabled: Bool) async -> UserDataSyncStatus {
        self.enabled = enabled
        return await status()
    }
    func syncNow() async -> UserDataSyncStatus {
        callCount += 1
        passContinuation.yield(callCount)
        if holdFirst && callCount == 1 {
            await withCheckedContinuation { firstGate = $0 }
        }
        return await status()
    }
    func releaseFirst() {
        holdFirst = false
        firstGate?.resume()
        firstGate = nil
    }
}
