import Foundation

struct PreloadExpansionMetadataUseCase {
    private let cardRepository: CardRepository
    private let resolveExpansionMetadataUseCase: ResolveExpansionMetadataUseCase
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        resolveExpansionMetadataUseCase: ResolveExpansionMetadataUseCase,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.resolveExpansionMetadataUseCase = resolveExpansionMetadataUseCase
        self.logger = logger
    }

    func execute(
        sets: [CardSet],
        onMetadataResolved: ((ExpansionComputedMetadata) async -> Void)? = nil
    ) async -> ExpansionMetadataPreloadResult {
        var metadata: [ExpansionComputedMetadata] = []
        var failures: [ExpansionMetadataPreloadFailure] = []

        await withTaskGroup(of: (CardSet, Result<ExpansionComputedMetadata, Error>).self) { group in
            for set in sets {
                group.addTask {
                    do {
                        if let cached = try self.resolveExpansionMetadataUseCase.cachedMetadata(for: set) {
                            self.logger?.debug("Using cached metadata for set \(set.code)")
                            return (set, .success(cached))
                        }

                        self.logger?.debug("Preloading metadata for set \(set.code)")
                        let cards = try await self.cardRepository.cards(set: set)
                        let resolved = try self.resolveExpansionMetadataUseCase.execute(set: set, cards: cards)
                        self.logger?.info("Preloaded metadata for set \(set.code)")
                        return (set, .success(resolved))
                    } catch {
                        self.logger?.warning("Failed preloading metadata for set \(set.code): \(error)")
                        return (set, .failure(error))
                    }
                }
            }

            for await (set, result) in group {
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
}
