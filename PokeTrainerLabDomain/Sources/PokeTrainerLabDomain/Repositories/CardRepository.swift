import Foundation

public protocol CardRepository: Sendable {
    func cards() async throws -> [PokemonCard]
    /// Cards and their gameplay-aware search index from the same catalog revision.
    func searchCatalog() async throws -> CardSearchCatalog
    func cards(language: CardLanguage) async throws -> [PokemonCard]
    func cards(variantIDs: Set<String>, deckLimitIDs: Set<String>, functionalCardIDs: Set<String>) async throws -> [PokemonCard]
    func cards(set: CardSet) async throws -> [PokemonCard]
    /// Deterministic lookup by composite identity `(id, language)`: the same
    /// card id can exist once per language, so language is never optional.
    /// Throws `CardRepositoryError.cardNotFound` when that exact row is absent.
    func card(id: PokemonCard.ID, language: CardLanguage) async throws -> PokemonCard
    /// Browsing may follow a display alias; exact stored-ID lookups remain unchanged.
    func cardForBrowsing(id: PokemonCard.ID, language: CardLanguage) async throws -> PokemonCard
    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard]
    func cards(matchingArchetypeIDs ids: Set<String>, language: CardLanguage?) async throws -> [PokemonCard]
    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard]
    /// Returns all variants (regular, reverse-holo, etch, …) for the given set
    /// abbreviation and collector-number numerator in the requested language.
    /// Throws `CardRepositoryError.setNotInCatalog` when the set has never been synced.
    func cards(setAbbreviation: String, collectorNumber: String, language: CardLanguage) async throws -> [PokemonCard]

    /// Lightweight projection of the whole catalog (no JSON-blob
    /// payloads) for list/artwork/identity needs. Same rows, same
    /// order as `cards()`; only the per-card payload shrinks.
    func cardSummaries() async throws -> [CardSummary]
    /// Lightweight projection restricted to one set and its language.
    func cardSummaries(set: CardSet) async throws -> [CardSummary]
    /// Lightweight projection restricted to one language.
    func cardSummaries(language: CardLanguage) async throws -> [CardSummary]
    /// Lightweight projection for exactly these variant IDs, in any
    /// language. Unknown IDs are absent from the result, never an
    /// error; an empty input returns empty without touching storage.
    /// Order follows the catalog scan, not the input order.
    func cardSummaries(variantIDs: [String]) async throws -> [CardSummary]
    /// Languages present in the catalog, without loading any card row
    /// payload. Order is unspecified; callers treat it as a set.
    func catalogLanguages() async throws -> [CardLanguage]
}

public struct CardSearchCatalog: Sendable {
    public let cards: [PokemonCard]
    public let index: [PokemonCard.ID: CardSearchIndex]

    public init(cards: [PokemonCard], index: [PokemonCard.ID: CardSearchIndex]) {
        self.cards = cards
        self.index = index
    }

    public static let empty = CardSearchCatalog(cards: [], index: [:])
}

public extension CardRepository {
    func searchCatalog() async throws -> CardSearchCatalog {
        let cards = try await cards()
        let index = try await BuildCardSearchIndexUseCase().buildCancellable(cards: cards)
        return CardSearchCatalog(cards: cards, index: index)
    }

    func cardForBrowsing(id: PokemonCard.ID, language: CardLanguage) async throws -> PokemonCard {
        try await card(id: id, language: language)
    }

    func cards(language: CardLanguage) async throws -> [PokemonCard] {
        try await cards().filter { $0.language == language }
    }

    func cards(variantIDs: Set<String>, deckLimitIDs: Set<String>, functionalCardIDs: Set<String>) async throws -> [PokemonCard] {
        guard !variantIDs.isEmpty || !deckLimitIDs.isEmpty || !functionalCardIDs.isEmpty else { return [] }
        return try await cards().filter {
            variantIDs.contains($0.id) || deckLimitIDs.contains($0.identity.deckLimitID)
                || functionalCardIDs.contains($0.identity.functionalCardID)
        }
    }

    func cards(matchingArchetypeIDs ids: Set<String>, language: CardLanguage? = nil) async throws -> [PokemonCard] {
        guard !ids.isEmpty else { return [] }
        return try await cards().filter { card in
            (language == nil || card.language == language)
                && card.identity.archetypeID.map(ids.contains) == true
        }
    }

    /// Default for mocks/previews and any repository without a real
    /// projection query: derives summaries from `cards()`, so
    /// behaviour is identical and only the storage-backed
    /// implementation gets the cheaper query.
    func cardSummaries() async throws -> [CardSummary] {
        try await cards().map(CardSummary.init(card:))
    }

    func cardSummaries(set: CardSet) async throws -> [CardSummary] {
        try await cards(set: set).map(CardSummary.init(card:))
    }

    func cardSummaries(language: CardLanguage) async throws -> [CardSummary] {
        try await cardSummaries().filter { $0.language == language }
    }

    func cardSummaries(variantIDs: [String]) async throws -> [CardSummary] {
        guard !variantIDs.isEmpty else { return [] }
        let wanted = Set(variantIDs)
        return try await cardSummaries().filter { wanted.contains($0.id) }
    }

    func catalogLanguages() async throws -> [CardLanguage] {
        Array(Set(try await cardSummaries().map(\.language)))
    }
}

public protocol CardSetRepository: Sendable {
    func sets(language: CardLanguage) async throws -> [CardSet]
    func setsBySeries(language: CardLanguage) async throws -> [(Series, [CardSet])]
}

public protocol CardOwnershipRepository: Sendable {
    func ownerships() async throws -> [CardOwnership]
    func ownerships(for variantIDs: Set<String>) async throws -> [CardOwnership]
    func ownership(for variantID: String) async throws -> CardOwnership?
    func save(_ ownership: CardOwnership) async throws
    /// Batch save for restore/iCloud apply: one storage transaction
    /// for the whole batch instead of one per row (O(n), not O(n)
    /// transactions). Later entries win on duplicate variant IDs,
    /// exactly as sequential `save` calls would leave them.
    func saveAll(_ ownerships: [CardOwnership]) async throws
    func deleteOwnership(for variantID: String) async throws
    /// Batch delete, same one-transaction contract as `saveAll`.
    /// Unknown variant IDs are ignored, as with `deleteOwnership`.
    func deleteOwnerships(for variantIDs: [String]) async throws
}

public extension CardOwnershipRepository {
    func ownerships(for variantIDs: Set<String>) async throws -> [CardOwnership] {
        guard !variantIDs.isEmpty else { return [] }
        return try await ownerships().filter { variantIDs.contains($0.variantID) }
    }

    func saveAll(_ ownerships: [CardOwnership]) async throws {
        for ownership in ownerships {
            try await save(ownership)
        }
    }

    func deleteOwnerships(for variantIDs: [String]) async throws {
        for variantID in variantIDs {
            try await deleteOwnership(for: variantID)
        }
    }
}

public protocol CardPricingRepository: Sendable {
    func pricing(for variantID: String) async throws -> CardPricing?
    func pricing(language: CardLanguage) async throws -> [CardPricing]
    func pricing(variantIDs: [String]) async throws -> [CardPricing]
    func save(_ pricing: [CardPricing]) async throws
}

public extension CardPricingRepository {
    func pricing(variantIDs: [String]) async throws -> [CardPricing] {
        var seen = Set<String>()
        var result: [CardPricing] = []
        for id in variantIDs where seen.insert(id).inserted {
            try Task.checkCancellation()
            if let price = try await pricing(for: id) { result.append(price) }
        }
        return result
    }
}
