import Foundation

/// Catalog/ownership health report for the debug section: duplicates,
/// missing dexIds/images, and ownership rows pointing at cards that are
/// no longer in the catalog (orphans after a resync or restore).
/// Pure and deterministic; examples are capped so the report stays small.
public struct CatalogHealthReport: Sendable, Equatable {
    public let totalCards: Int
    public let duplicateCardIDs: [String]
    public let pokemonCardsWithoutDexID: Int
    public let cardsWithoutImage: Int
    public let totalOwnershipRows: Int
    public let duplicateOwnershipIDs: [String]
    public let orphanOwnershipIDs: [String]
    public let ownedCopiesTotal: Int

    public var isHealthy: Bool {
        duplicateCardIDs.isEmpty && duplicateOwnershipIDs.isEmpty
            && orphanOwnershipIDs.isEmpty
    }
}

public struct CatalogHealthUseCase: Sendable {
    public struct Input: Sendable {
        public let cards: [PokemonCard]
        public let ownerships: [CardOwnership]

        public init(cards: [PokemonCard], ownerships: [CardOwnership]) {
            self.cards = cards
            self.ownerships = ownerships
        }
    }

    public init() {}

    public func execute(_ input: Input) -> CatalogHealthReport {
        let cardIDs = input.cards.map(\.id)
        let cardIDSet = Set(cardIDs)
        let ownershipIDs = input.ownerships.map(\.variantID)
        return CatalogHealthReport(
            totalCards: input.cards.count,
            duplicateCardIDs: duplicates(in: cardIDs),
            pokemonCardsWithoutDexID: input.cards.filter {
                $0.cardType == .pokemon && ($0.pokemonDetails?.dexIDs.isEmpty ?? true)
            }.count,
            cardsWithoutImage: input.cards.filter { $0.images.front == nil }.count,
            totalOwnershipRows: input.ownerships.count,
            duplicateOwnershipIDs: duplicates(in: ownershipIDs),
            orphanOwnershipIDs: Array(
                Set(ownershipIDs.filter { !cardIDSet.contains($0) }).sorted().prefix(50)
            ),
            ownedCopiesTotal: Int.saturatedSum(
                input.ownerships.map { max(0, $0.copiesCount) }
            )
        )
    }

    private func duplicates(in ids: [String]) -> [String] {
        var seen: Set<String> = []
        var duplicated: Set<String> = []
        for id in ids where !seen.insert(id).inserted {
            duplicated.insert(id)
        }
        return Array(duplicated.sorted().prefix(50))
    }
}

/// Explicit ownership repair plan: merge duplicated rows (keep the row
/// with more copies, newest as tie-break — same rule as
/// `dictionaryByVariantID`) and delete orphan rows. Planning is pure;
/// applying it is a user-confirmed action in Settings, never automatic.
public struct OwnershipRepairUseCase: Sendable {
    public struct Plan: Sendable, Equatable {
        /// Rows to save (merged duplicates whose kept row changed).
        public let saves: [CardOwnership]
        /// variantIDs to delete (orphans).
        public let deletions: [String]

        public var isEmpty: Bool { saves.isEmpty && deletions.isEmpty }
    }

    public init() {}

    public func plan(cards: [PokemonCard], ownerships: [CardOwnership]) -> Plan {
        let cardIDSet = Set(cards.map(\.id))
        let orphans = Set(ownerships.map(\.variantID).filter { !cardIDSet.contains($0) })
        let kept = ownerships
            .filter { !orphans.contains($0.variantID) }
            .dictionaryByVariantID()
        let counts = Dictionary(grouping: ownerships, by: \.variantID).mapValues(\.count)
        let saves = kept.values
            .filter { (counts[$0.variantID] ?? 0) > 1 }
            .sorted { $0.variantID < $1.variantID }
        return Plan(saves: saves, deletions: orphans.sorted())
    }
}
