import Foundation

/// Persistence for deck variant snapshots. Implementations must keep the
/// invariant that at most one variant per deck is marked current when a
/// variant is saved with `isCurrent == true`.
public protocol DeckVariantRepository: Sendable {
    func variants(deckID: Deck.ID) async throws -> [DeckVariant]
    func allVariants() async throws -> [DeckVariant]
    func save(_ variant: DeckVariant) async throws
    /// Removes the variant. Matches recorded with it keep their deck link
    /// and lose only the variant link, so deck/global statistics survive.
    func deleteVariant(id: DeckVariant.ID) async throws
}
