import Foundation

struct ResolveExpansionMetadataUseCase {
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

    func execute(
        set: CardSet,
        cards: [PokemonCard]
    ) async throws -> ExpansionComputedMetadata {
        if let cachedMetadata = try await cachedMetadata(for: set) {
            return cachedMetadata
        }

        let metadata = buildExpansionMetadataUseCase.execute(
            set: set,
            cards: cards
        )

        try await cacheStore?.save(
            metadata,
            for: set
        )

        return metadata
    }
}
