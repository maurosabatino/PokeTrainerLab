import Foundation
import Testing
@testable import PokeTrainerLabDomain

/// The shared sync/image download cap: limit, grant order and
/// cancellation. No live network; waiters are plain tasks and queue
/// states are polled with a deadline instead of fixed sleeps.
@Suite(.serialized)
final class DownloadConcurrencyGateTests {
    @Test
    func test_limitIsNeverExceededAcrossManyWaiters() async throws {
        let gate = DownloadConcurrencyGate(limit: 2)
        let probe = GateProbe()
        let tasks = (0 ..< 6).map { _ in
            Task {
                try await gate.acquire(priority: .background)
                await probe.enter()
                await probe.exit()
                await gate.release()
            }
        }
        await waitUntil { await probe.active == 2 }
        // Give the remaining tasks their chance to (incorrectly) start.
        try await Task.sleep(for: .milliseconds(100))
        let startedWhileFull = await probe.started
        #expect(startedWhileFull == 2, Comment(rawValue: "only the limit may run at once"))
        await probe.open()
        for task in tasks { try await task.value }
        let peak = await probe.peak
        let started = await probe.started
        #expect(peak == 2)
        #expect(started == 6, Comment(rawValue: "every waiter eventually runs"))
    }

    @Test
    func test_grantsByPriorityThenFIFO() async throws {
        let gate = DownloadConcurrencyGate(limit: 1)
        let recorder = OrderRecorder()
        try await gate.acquire()
        let background = waiter(gate: gate, priority: .background, name: "background", recorder: recorder)
        await waitUntil { await gate.queuedWaiterCount == 1 }
        let standard = waiter(gate: gate, priority: .standard, name: "standard", recorder: recorder)
        await waitUntil { await gate.queuedWaiterCount == 2 }
        let interactive = waiter(gate: gate, priority: .interactive, name: "interactive", recorder: recorder)
        await waitUntil { await gate.queuedWaiterCount == 3 }
        await gate.release()
        try await background.value
        try await standard.value
        try await interactive.value
        let order = await recorder.order
        #expect(order == ["interactive", "standard", "background"])
    }

    @Test
    func test_promoteRaisesQueuedWaiter() async throws {
        let gate = DownloadConcurrencyGate(limit: 1)
        let recorder = OrderRecorder()
        try await gate.acquire()
        let first = waiter(gate: gate, priority: .background, name: "first", recorder: recorder)
        await waitUntil { await gate.queuedWaiterCount == 1 }
        let promotedTicket = DownloadConcurrencyGate.Ticket()
        let promoted = Task {
            try await gate.acquire(ticket: promotedTicket, priority: .background)
            await recorder.append("promoted")
            await gate.release()
        }
        await waitUntil { await gate.queuedWaiterCount == 2 }
        await gate.promote(ticket: promotedTicket, to: .interactive)
        await gate.release()
        try await first.value
        try await promoted.value
        let order = await recorder.order
        #expect(order == ["promoted", "first"], Comment(rawValue: "visible waiter jumps the background queue"))
    }

    @Test
    func test_cancelledWaiterLeavesQueueAndPermitIsNotLost() async throws {
        let gate = DownloadConcurrencyGate(limit: 1)
        let recorder = OrderRecorder()
        try await gate.acquire()
        let cancelled = waiter(gate: gate, priority: .background, name: "cancelled", recorder: recorder)
        await waitUntil { await gate.queuedWaiterCount == 1 }
        let next = waiter(gate: gate, priority: .background, name: "next", recorder: recorder)
        await waitUntil { await gate.queuedWaiterCount == 2 }
        cancelled.cancel()
        do {
            try await cancelled.value
            Issue.record(Comment(rawValue: "cancelled waiter must throw"))
        } catch {
            #expect(error is CancellationError)
        }
        await waitUntil { await gate.queuedWaiterCount == 1 }
        await gate.release()
        try await next.value
        let order = await recorder.order
        #expect(order == ["next"], Comment(rawValue: "cancellation does not eat the grant"))
        // No permit leaked: the gate is usable again at full limit.
        try await gate.acquire()
        await gate.release()
    }

    @Test
    func test_extraReleaseDoesNotInflateLimit() async throws {
        let gate = DownloadConcurrencyGate(limit: 1)
        let recorder = OrderRecorder()
        await gate.release()
        try await gate.acquire()
        let queued = waiter(gate: gate, priority: .standard, name: "queued", recorder: recorder)
        await waitUntil { await gate.queuedWaiterCount == 1 }
        try await Task.sleep(for: .milliseconds(50))
        let order = await recorder.order
        #expect(order.isEmpty, Comment(rawValue: "waiter stays queued despite the extra release"))
        queued.cancel()
        _ = try? await queued.value
        await gate.release()
    }

    private func waiter(
        gate: DownloadConcurrencyGate,
        priority: DownloadConcurrencyGate.Priority,
        name: String,
        recorder: OrderRecorder
    ) -> Task<Void, Error> {
        Task {
            try await gate.acquire(priority: priority)
            await recorder.append(name)
            await gate.release()
        }
    }

    private func waitUntil(_ condition: @Sendable () async -> Bool) async {
        for _ in 0 ..< 400 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        Issue.record(Comment(rawValue: "condition not met within deadline"))
    }
}

/// Counts concurrent holders and holds them until opened.
private actor GateProbe {
    private(set) var active = 0
    private(set) var started = 0
    private(set) var peak = 0
    private var isOpen = false
    private var held: [CheckedContinuation<Void, Never>] = []

    func enter() async {
        active += 1
        started += 1
        peak = max(peak, active)
        if !isOpen {
            await withCheckedContinuation { held.append($0) }
        }
    }

    func exit() {
        active -= 1
    }

    func open() {
        isOpen = true
        held.forEach { $0.resume() }
        held = []
    }
}

private actor OrderRecorder {
    private(set) var order: [String] = []

    func append(_ name: String) {
        order.append(name)
    }
}
