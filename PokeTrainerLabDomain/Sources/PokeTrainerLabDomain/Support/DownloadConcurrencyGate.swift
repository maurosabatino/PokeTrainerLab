import Foundation

/// Global cap on simultaneous sync/image downloads (performance audit
/// 2026-12-19). Each subsystem already had its own sliding window —
/// open-set prefetch 4, offline artwork 6, set branding 2, sync detail
/// fetches 6 — but the windows summed when they overlapped, and visible
/// cells had no cap at all. One gate instance is shared by the card
/// data source and the image pipeline (composition root owns it), so
/// the total in flight is bounded no matter which windows are open;
/// each caller's window still provides backpressure by only enqueueing
/// a bounded number of tasks in the first place.
///
/// Waiters are granted by priority, FIFO within a priority: a visible
/// image jumps queued prefetch work, sync detail fetches run ahead of
/// background warming. A queued waiter whose task is cancelled is
/// removed and throws `CancellationError`; a waiter cancelled in the
/// same instant it is granted hands the permit straight back, so a
/// permit is never leaked or granted twice. Callers must `release()`
/// exactly once per successful `acquire`.
public actor DownloadConcurrencyGate {
    /// Grant order for queued downloads. Raw values are the rank:
    /// lower runs first.
    public enum Priority: Int, Comparable, Sendable {
        /// A person is looking at the result (visible image).
        case interactive = 0
        /// Sync set/card detail fetches.
        case standard = 1
        /// Prefetch, offline artwork and set branding.
        case background = 2

        public static func < (lhs: Priority, rhs: Priority) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    /// Identity of one queued (or running) download, so a later,
    /// higher-priority waiter joining the same coalesced download can
    /// `promote` it instead of waiting behind background work.
    public struct Ticket: Hashable, Sendable {
        let id: UUID

        public init() {
            id = UUID()
        }
    }

    /// Maximum downloads in flight across every caller sharing this
    /// gate. Six matches the largest single window that existed
    /// before (sync details / offline artwork), so no subsystem alone
    /// gets slower; only their sum is capped.
    public let limit: Int

    private var activeCount = 0
    private var nextSequence = 0
    private var waiters: [Waiter] = []

    private struct Waiter {
        let ticket: Ticket
        var priority: Priority
        let sequence: Int
        let continuation: CheckedContinuation<Void, Error>
    }

    public init(limit: Int = 6) {
        self.limit = max(1, limit)
    }

    /// Waits for a permit. Throws `CancellationError` if the task is
    /// cancelled before or while waiting (or in the instant the permit
    /// is granted, in which case the permit is handed back first).
    public func acquire(ticket: Ticket = Ticket(), priority: Priority = .standard) async throws {
        try Task.checkCancellation()
        if activeCount < limit {
            activeCount += 1
            if Task.isCancelled {
                release()
                throw CancellationError()
            }
            return
        }
        nextSequence += 1
        let sequence = nextSequence
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                waiters.append(Waiter(
                    ticket: ticket, priority: priority, sequence: sequence, continuation: continuation
                ))
            }
        } onCancel: {
            Task { await self.cancelWaiter(ticket: ticket) }
        }
        if Task.isCancelled {
            release()
            throw CancellationError()
        }
    }

    /// Returns one permit, transferring it directly to the
    /// highest-priority queued waiter (FIFO within a priority) when
    /// there is one. Extra releases are ignored rather than inflating
    /// the limit.
    public func release() {
        guard activeCount > 0 else { return }
        guard let index = waiters.indices.min(by: { isOrderedBefore(waiters[$0], waiters[$1]) }) else {
            activeCount -= 1
            return
        }
        waiters.remove(at: index).continuation.resume()
    }

    /// Raises a queued download's priority (never lowers it). No-op
    /// when the download already holds a permit or has finished.
    public func promote(ticket: Ticket, to priority: Priority) {
        guard let index = waiters.firstIndex(where: { $0.ticket == ticket }) else { return }
        if priority < waiters[index].priority {
            waiters[index].priority = priority
        }
    }

    /// Queued waiters, for tests and diagnostics.
    var queuedWaiterCount: Int { waiters.count }

    private func cancelWaiter(ticket: Ticket) {
        guard let index = waiters.firstIndex(where: { $0.ticket == ticket }) else { return }
        waiters.remove(at: index).continuation.resume(throwing: CancellationError())
    }

    private func isOrderedBefore(_ lhs: Waiter, _ rhs: Waiter) -> Bool {
        lhs.priority != rhs.priority ? lhs.priority < rhs.priority : lhs.sequence < rhs.sequence
    }
}
