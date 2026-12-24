import Foundation
import PokeTrainerLabDomain

/// App-level use case that orchestrates `BuildExpansionMetadataUseCase`
/// (Domain) with a local `ExpansionMetadataCacheStore` (infrastructure).
/// Lives in the app target because the cache store is not a domain concept.
struct ResolveExpansionMetadataUseCase: Sendable {
    private let buildExpansionMetadataUseCase: BuildExpansionMetadataUseCase
    private let cacheStore: ExpansionMetadataCacheStore?

    init(
        buildExpansionMetadataUseCase: BuildExpansionMetadataUseCase = BuildExpansionMetadataUseCase(),
        cacheStore: ExpansionMetadataCacheStore? = nil
    ) {
        self.buildExpansionMetadataUseCase = buildExpansionMetadataUseCase
        self.cacheStore = cacheStore
    }

    func cachedMetadata(for set: CardSet) async throws -> ExpansionComputedMetadata? {
        try await cacheStore?.metadata(for: set)
    }

    func execute(set: CardSet, cards: [PokemonCard]) async throws -> ExpansionComputedMetadata {
        if let cached = try await cachedMetadata(for: set) { return cached }
        let metadata = buildExpansionMetadataUseCase.execute(set: set, cards: cards)
        return try await cache(metadata, for: set)
    }

    func executeOnCacheMiss(set: CardSet, summaries: [CardSummary]) async throws -> ExpansionComputedMetadata {
        try await cache(buildExpansionMetadataUseCase.execute(set: set, summaries: summaries), for: set)
    }

    private func cache(_ metadata: ExpansionComputedMetadata, for set: CardSet) async throws -> ExpansionComputedMetadata {
        // Never persist a zero-slot result for a set that upstream
        // says has cards: it was computed before the download and
        // would freeze the counter at `0 / 0`.
        if metadata.regularSlotsCount > 0 || set.expectedCardCount == 0 {
            try await cacheStore?.save(metadata, for: set)
        }
        return metadata
    }
}
