import Foundation

struct PreloadExpansionMetadataUseCase {
    /// Bounded so a cold start doesn't run one download + decode per set
    /// simultaneously, saturating CPU/network on device while the UI loads.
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

    func execute(
        sets: [CardSet],
        onMetadataResolved: ((ExpansionComputedMetadata) async -> Void)? = nil
    ) async -> ExpansionMetadataPreloadResult {
        var metadata: [ExpansionComputedMetadata] = []
        var failures: [ExpansionMetadataPreloadFailure] = []

        await withTaskGroup(of: (CardSet, Result<ExpansionComputedMetadata, Error>).self) { group in
            var nextIndex = 0

            while nextIndex < min(maxConcurrentLoads, sets.count) {
                let nextSet = sets[nextIndex]
                nextIndex += 1
                group.addTask {
                    await self.resolveMetadata(for: nextSet)
                }
            }

            for await (set, result) in group {
                if nextIndex < sets.count {
                    let nextSet = sets[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        await self.resolveMetadata(for: nextSet)
                    }
                }

                switch result {
                case let .success(resolvedMetadata):
                    metadata.append(resolvedMetadata)
                    if let onMetadataResolved {
                        await onMetadataResolved(resolvedMetadata)
                    }

                case let .failure(error):
                    failures.append(
                        ExpansionMetadataPreloadFailure(
                            setID: set.id,
                            setCode: set.code,
                            message: String(describing: error)
                        )
                    )
                }
            }
        }

        return ExpansionMetadataPreloadResult(
            metadata: metadata,
            failures: failures
        )
    }

    private func resolveMetadata(
        for set: CardSet
    ) async -> (CardSet, Result<ExpansionComputedMetadata, Error>) {
        do {
            if let cached = try await resolveExpansionMetadataUseCase.cachedMetadata(for: set) {
                logger?.debug("Using cached metadata for set \(set.code)")
                return (set, .success(cached))
            }

            logger?.debug("Preloading metadata for set \(set.code)")
            let cards = try await cardRepository.cards(set: set)
            let resolved = try await resolveExpansionMetadataUseCase.execute(set: set, cards: cards)
            logger?.info("Preloaded metadata for set \(set.code)")
            return (set, .success(resolved))
        } catch {
            logger?.warning("Failed preloading metadata for set \(set.code): \(error)")
            return (set, .failure(error))
        }
    }
}
