import Foundation

/// Composition of a `CardSet` with the expansion-level pre-computed metadata
/// and (optionally) the user's ownership snapshot for that set. The single
/// value type Collection/Expansion views consume to render a set tile.
public struct CollectionSetSummary: Sendable, Hashable, Identifiable, Codable {
    public let cardSet: CardSet
    public let metadata: ExpansionComputedMetadata?
    public let ownershipSummary: ExpansionOwnershipSummary?
    /// Presentation-only extra sections; the parent CardSet is unmodified.
    public let companionSets: [CardSet]?
    private let groupedTotalCount: Int?

    public init(
        cardSet: CardSet,
        metadata: ExpansionComputedMetadata? = nil,
        ownershipSummary: ExpansionOwnershipSummary? = nil,
        companionSets: [CardSet]? = nil,
        groupedTotalCount: Int? = nil
    ) {
        self.cardSet = cardSet
        self.metadata = metadata
        self.ownershipSummary = ownershipSummary
        self.companionSets = companionSets
        self.groupedTotalCount = groupedTotalCount
    }

    public var id: String {
        cardSet.id
    }

    /// Display total for the collection counter. Computed metadata can
    /// be stale (built before the set's cards were downloaded, when it
    /// counted zero slots); the upstream card count is the floor, so a
    /// downloaded set never renders as `0 / 0`.
    public var totalCount: Int {
        groupedTotalCount ?? max(metadata?.regularSlotsCount ?? 0, cardSet.expectedCardCount)
    }

    public var sectionSets: [CardSet] {
        [cardSet] + (companionSets ?? [])
    }

    /// Project the separately synced physical sections as one catalog tile.
    /// Ownership totals are joined only when both summaries are available.
    public static func groupedForCatalog(_ summaries: [Self]) -> [Self] {
        let sets = summaries.map(\.cardSet)
        let visible = Set(ExpansionSectionFamily.collapse(sets).map(\.id))
        let byID = Dictionary(summaries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return summaries.filter { visible.contains($0.id) }.map { parent in
            let sections = ExpansionSectionFamily.sections(for: parent.cardSet, available: sets)
            guard sections.count == 2, sections[0].id == parent.id,
                  let child = byID[sections[1].id] else { return parent }
            let total = parent.totalCount + child.totalCount
            let ownership: ExpansionOwnershipSummary? = if let main = parent.ownershipSummary, let classic = child.ownershipSummary {
                .init(
                    setID: parent.id,
                    ownedRegularSlotsCount: main.ownedRegularSlotsCount + classic.ownedRegularSlotsCount,
                    totalRegularSlotsCount: total,
                    ownedMasterVariantsCount: main.ownedMasterVariantsCount + classic.ownedMasterVariantsCount,
                    totalMasterVariantsCount: main.totalMasterVariantsCount + classic.totalMasterVariantsCount
                )
            } else {
                nil
            }
            return .init(
                cardSet: parent.cardSet,
                metadata: parent.metadata,
                ownershipSummary: ownership,
                companionSets: [child.cardSet],
                groupedTotalCount: total
            )
        }
    }
}
