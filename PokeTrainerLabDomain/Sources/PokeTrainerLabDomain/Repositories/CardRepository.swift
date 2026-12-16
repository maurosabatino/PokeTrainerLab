import Foundation

public protocol CardRepository: Sendable {
    func cards() async throws -> [PokemonCard]
    func cards(set: CardSet) async throws -> [PokemonCard]
    /// Deterministic lookup by composite identity `(id, language)`: the same
    /// card id can exist once per language, so language is never optional.
    /// Throws `CardRepositoryError.cardNotFound` when that exact row is absent.
    func card(id: PokemonCard.ID, language: CardLanguage) async throws -> PokemonCard
    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard]
    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard]
    /// Returns all variants (regular, reverse-holo, etch, …) for the given set
    /// abbreviation and collector-number numerator in the requested language.
    /// Throws `CardRepositoryError.setNotInCatalog` when the set has never been synced.
    func cards(setAbbreviation: String, collectorNumber: String, language: CardLanguage) async throws -> [PokemonCard]
}

public protocol CardSetRepository: Sendable {
    func sets(language: CardLanguage) async throws -> [CardSet]
    func setsBySeries(language: CardLanguage) async throws -> [(Series, [CardSet])]
}

public protocol CardOwnershipRepository: Sendable {
    func ownerships() async throws -> [CardOwnership]
    func ownership(for variantID: String) async throws -> CardOwnership?
    func save(_ ownership: CardOwnership) async throws
    func deleteOwnership(for variantID: String) async throws
}

public protocol CardPricingRepository: Sendable {
    func pricing(for variantID: String) async throws -> CardPricing?
    func pricing(language: CardLanguage) async throws -> [CardPricing]
    func save(_ pricing: [CardPricing]) async throws
}
