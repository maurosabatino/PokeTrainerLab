import Foundation
import PokeTrainerLabDomain

/// Pre-warms expansion metadata for a list of sets in parallel. App-level
/// because it ties together a Domain use case + an infrastructure cache store
/// + an `AppLogger`.
struct PreloadExpansionMetadataUseCase: Sendable {
    /// Bounded so a cold start doesn't fan out one decode per set.
    private let maxConcurrentLoads: Int
    private let cardRepository: CardRepository
    private let resolveExpansionMetadataUseCase: ResolveExpansionMetadataUseCase
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        resolveExpansionMetadataUseCase: ResolveExpansionMetadataUseCase,
        maxConcurrentLoads: Int = 4,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.resolveExpansionMetadataUseCase = resolveExpansionMetadataUseCase
        self.maxConcurrentLoads = maxConcurrentLoads
        self.logger = logger
    }

    @concurrent
    func execute(sets: [CardSet]) async -> ExpansionMetadataPreloadResult {
        let interval = PerformanceSignpost.begin("Collection.Metadata")
        defer { PerformanceSignpost.end("Collection.Metadata", interval) }
        var metadata: [ExpansionComputedMetadata] = []
        var failures: [ExpansionMetadataPreloadFailure] = []

        await withTaskGroup(of: (CardSet, Result<ExpansionComputedMetadata, Error>).self) { group in
            var nextIndex = 0
            while nextIndex < min(maxConcurrentLoads, sets.count) {
                let nextSet = sets[nextIndex]
                nextIndex += 1
                group.addTask { await resolveMetadata(for: nextSet) }
            }
            for await (set, result) in group {
                guard !Task.isCancelled else {
                    group.cancelAll()
                    break
                }
                if nextIndex < sets.count {
                    let nextSet = sets[nextIndex]
                    nextIndex += 1
                    group.addTask { await resolveMetadata(for: nextSet) }
                }
                switch result {
                case let .success(resolved):
                    metadata.append(resolved)
                case let .failure(error):
                    failures.append(ExpansionMetadataPreloadFailure(
                        setID: set.id, setCode: set.code, message: String(describing: error)
                    ))
                }
            }
        }
        return ExpansionMetadataPreloadResult(metadata: metadata, failures: failures)
    }

    private func resolveMetadata(for set: CardSet) async -> (CardSet, Result<ExpansionComputedMetadata, Error>) {
        do {
            try Task.checkCancellation()
            if let cached = try await resolveExpansionMetadataUseCase.cachedMetadata(for: set) {
                logger?.debug("Using cached metadata for set \(set.code)")
                return (set, .success(cached))
            }
            logger?.debug("Preloading metadata for set \(set.code)")
            let interval = PerformanceSignpost.begin("Collection.MetadataCacheMiss")
            defer { PerformanceSignpost.end("Collection.MetadataCacheMiss", interval) }
            let summaries = try await cardRepository.cardSummaries(set: set)
            try Task.checkCancellation()
            let resolved = try await resolveExpansionMetadataUseCase.executeOnCacheMiss(set: set, summaries: summaries)
            logger?.info("Preloaded metadata for set \(set.code)")
            return (set, .success(resolved))
        } catch is CancellationError {
            return (set, .failure(CancellationError()))
        } catch {
            logger?.warning("Failed preloading metadata for set \(set.code): \(error)")
            return (set, .failure(error))
        }
    }
}
