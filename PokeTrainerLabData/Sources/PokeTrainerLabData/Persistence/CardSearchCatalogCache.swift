import Foundation
import GRDB
import PokeTrainerLabDomain

/// Shares one full-rule search index between callers on the same DB.
/// The writer marks committed catalog edits synchronously: a lookup after a
/// sync/reset never joins a build from the previous revision. Ownership and
/// pricing writes do not invalidate this catalog-only cache.
actor CardSearchCatalogCache {
    private struct Job {
        let revision: UInt64
        let id: UUID
        let task: Task<CardSearchCatalog, Error>
    }

    private let revision: Revision
    private let observation: AnyDatabaseCancellable
    private var job: Job?
    private var eviction: Task<Void, Never>?

    init(writer: any DatabaseWriter) {
        let revision = Revision()
        self.revision = revision
        observation = DatabaseRegionObservation(tracking: PokemonCardRecord.all()).start(
            in: writer,
            onError: { _ in revision.disable() },
            onChange: { _ in revision.advance() }
        )
    }

    func snapshot(
        load: @escaping @Sendable () async throws -> CardSearchCatalog
    ) async throws -> CardSearchCatalog {
        try Task.checkCancellation()
        guard let revision = revision.current else { return try await load() }
        let current: Job
        if let job, job.revision == revision {
            current = job
        } else {
            eviction?.cancel()
            current = Job(revision: revision, id: UUID(), task: Task.detached(priority: .userInitiated, operation: load))
            job = current
        }
        let snapshot: CardSearchCatalog
        do {
            snapshot = try await current.task.value
        } catch {
            if job?.id == current.id { job = nil }
            throw error
        }
        if job?.id == current.id {
            // Do not keep full catalog objects alive indefinitely when
            // neither search surface is being used.
            eviction?.cancel()
            eviction = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                await self?.evict(id: current.id)
            }
        }
        try Task.checkCancellation()
        return snapshot
    }

    private func evict(id: UUID) {
        if job?.id == id { job = nil }
    }

    private final class Revision: @unchecked Sendable {
        private let lock = NSLock()
        private var value: UInt64? = 0

        var current: UInt64? { lock.withLock { value } }

        func advance() {
            lock.withLock { if let value { self.value = value &+ 1 } }
        }

        func disable() { lock.withLock { value = nil } }
    }
}
