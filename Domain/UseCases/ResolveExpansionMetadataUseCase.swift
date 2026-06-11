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

    func cachedMetadata(for set: CardSet) throws -> ExpansionComputedMetadata? {
        try cacheStore?.metadata(for: set)
    }

    func execute(
        set: CardSet,
        cards: [PokemonCard]
    ) throws -> ExpansionComputedMetadata {
        if let cachedMetadata = try cachedMetadata(for: set) {
            return cachedMetadata
        }

        let metadata = buildExpansionMetadataUseCase.execute(
            set: set,
            cards: cards
        )

        try cacheStore?.save(
            metadata,
            for: set
        )

        return metadata
    }
}
