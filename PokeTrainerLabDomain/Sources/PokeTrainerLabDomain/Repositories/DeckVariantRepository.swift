import Foundation

/// Persistence for deck variant snapshots. Implementations must keep the
/// invariant that at most one variant per deck is marked current when a
/// variant is saved with `isCurrent == true`.
public protocol DeckVariantRepository: Sendable {
    func variants(deckID: Deck.ID) async throws -> [DeckVariant]
    func allVariants() async throws -> [DeckVariant]
    func save(_ variant: DeckVariant) async throws
    /// Batch save, one archive rewrite for the whole batch. Entries
    /// apply in order, so the current-variant invariant ends exactly
    /// as sequential `save` calls would leave it (the last current
    /// variant per deck wins); a failure applies nothing.
    func saveAll(_ variants: [DeckVariant]) async throws
    /// Removes the variant. Matches recorded with it keep their deck link
    /// and lose only the variant link, so deck/global statistics survive.
    func deleteVariant(id: DeckVariant.ID) async throws
    /// Batch delete, one archive rewrite; matches lose the variant
    /// link of every deleted variant, unknown IDs are ignored.
    func deleteVariants(ids: [DeckVariant.ID]) async throws
}

public extension DeckVariantRepository {
    func saveAll(_ variants: [DeckVariant]) async throws {
        for variant in variants {
            try await save(variant)
        }
    }

    func deleteVariants(ids: [DeckVariant.ID]) async throws {
        for id in ids {
            try await deleteVariant(id: id)
        }
    }
}
