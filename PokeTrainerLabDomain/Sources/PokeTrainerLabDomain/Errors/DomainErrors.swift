import Foundation

/// Errors emitted by `CardRepository`. Defined in the domain so use cases can
/// catch them without importing any data-layer type.
public enum CardRepositoryError: Error, Sendable, Equatable {
    /// The set abbreviation has no matching row in the local catalog.
    /// Callers should map this to `DeckImportResolutionIssue.setNotInCatalog`.
    case setNotInCatalog(abbreviation: String)
    /// The variant id was not found in the local catalog.
    case cardNotFound(id: PokemonCard.ID)
}

public enum DeckRepositoryError: Error, Sendable, Equatable {
    case notFound(id: Deck.ID)
    case persistenceUnavailable(message: String)
}

public enum CardOwnershipRepositoryError: Error, Sendable, Equatable {
    case persistenceUnavailable(message: String)
}

public enum MatchRecordRepositoryError: Error, Sendable, Equatable {
    case notFound(id: MatchRecord.ID)
    case persistenceUnavailable(message: String)
}

public enum MatchupMatrixRepositoryError: Error, Sendable, Equatable {
    case notFound(id: MatchupEntry.ID)
    case persistenceUnavailable(message: String)
}

public enum DeckNoteRepositoryError: Error, Sendable, Equatable {
    case persistenceUnavailable(message: String)
}

/// Errors emitted by use cases (logic-level, not I/O level).
public enum DeckImportError: Error, Sendable, Equatable {
    case emptyInput
    case noResolvableLines
}

public enum AnalyzeDeckGapError: Error, Sendable, Equatable {
    case emptyDeck
}

public enum DeckRotationError: Error, Sendable, Equatable {
    case missingCardCatalog
}
