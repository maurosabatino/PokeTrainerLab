import Foundation

/// Sets or replaces the per-(deck × opponent archetype) assessment in the
/// matchup matrix. Upsert semantics — caller doesn't need to know whether the
/// entry already exists.
public struct UpdateMatchupAssessmentUseCase: Sendable {
    public init() {}

    public func execute(_ entry: MatchupEntry, repository: MatchupMatrixRepository) async throws {
        try await repository.save(entry)
    }
}

/// Computes the aggregate matrix snapshot for a deck. Pulls per-entry rows from
/// the repository and folds them into a `DeckMatchupMatrix`.
public struct LoadDeckMatchupMatrixUseCase: Sendable {
    public init() {}

    public func execute(deckID: Deck.ID, repository: MatchupMatrixRepository) async throws -> DeckMatchupMatrix {
        let entries = try await repository.entries(deckID: deckID)
        return DeckMatchupMatrix(deckID: deckID, entries: entries)
    }
}
