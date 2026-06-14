import Foundation

protocol CardRepository {
    func cards() async throws -> [PokemonCard]
    func cards(set: CardSet) async throws -> [PokemonCard]
    func card(id: PokemonCard.ID) async throws -> PokemonCard
    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard]
    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard]

    /// Returns all variants (regular, reverse-holo, etch, …) for the given set abbreviation
    /// and collector-number numerator in the requested language.
    ///
    /// - Throws: `CardRepositoryError.setNotInCatalog` when `setAbbreviation` is not present
    ///   in the local catalog (i.e. the set has never been synced). Callers should map this to
    ///   `DeckImportResolutionIssue.setNotInCatalog` rather than treating it as a plain error.
    func cards(setAbbreviation: String, collectorNumber: String, language: CardLanguage) async throws -> [PokemonCard]
}

/// Domain-level errors for `CardRepository`. Defined here so the Domain layer can catch them
/// without importing any Data types.
enum CardRepositoryError: Error {
    /// The set abbreviation (e.g. "BRS") has no matching row in `cardSet`. The set is not in
    /// the local catalog and its cards cannot be resolved.
    case setNotInCatalog(abbreviation: String)
}
