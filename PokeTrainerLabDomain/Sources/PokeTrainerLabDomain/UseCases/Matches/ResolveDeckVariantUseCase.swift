import Foundation

/// A not-yet-created variant for the deck's current list, with the diff
/// against the variant it would replace. Shown to the player for explicit
/// confirmation when the replaced variant already has recorded matches.
public struct DeckVariantProposal: Sendable, Hashable {
    public let deckID: Deck.ID
    public let suggestedName: String
    public let entries: [DeckVariantEntry]
    public let contentHash: String
    public let parentVariantID: UUID?
    public let diff: [DeckVariantDiffEntry]

    public init(
        deckID: Deck.ID,
        suggestedName: String,
        entries: [DeckVariantEntry],
        parentVariantID: UUID?,
        diff: [DeckVariantDiffEntry]
    ) {
        self.deckID = deckID
        self.suggestedName = suggestedName
        self.entries = entries
        self.contentHash = DeckVariant.contentHash(for: entries)
        self.parentVariantID = parentVariantID
        self.diff = diff
    }

    public func makeVariant(createdAt: Date = Date()) -> DeckVariant {
        DeckVariant(
            deckID: deckID,
            name: suggestedName,
            createdAt: createdAt,
            entries: entries,
            parentVariantID: parentVariantID,
            isCurrent: true
        )
    }
}

/// What should happen to variant tracking for a deck's current list.
public enum DeckVariantResolution: Sendable, Hashable {
    /// The current list already exists as a variant: reuse it, statistics
    /// for the same list sum together. Carries the variant to persist if
    /// its current/archived flags need updating, else the stored variant.
    case reuse(DeckVariant)
    /// No variant exists yet, or the current one has no matches and can be
    /// silently re-snapshotted: persist this variant as current.
    case saveSilently(DeckVariant)
    /// The list changed after matches were recorded on the current variant.
    /// Nothing is created until the player confirms the proposal.
    case proposalNeeded(DeckVariantProposal)
}

/// Typed input for `ResolveDeckVariantUseCase`.
public struct DeckVariantResolutionInput: Sendable {
    public let deck: Deck
    public let variants: [DeckVariant]
    /// Recorded matches per variant id, for the deck being resolved.
    public let matchCountsByVariantID: [DeckVariant.ID: Int]
    public let now: Date

    public init(
        deck: Deck,
        variants: [DeckVariant],
        matchCountsByVariantID: [DeckVariant.ID: Int],
        now: Date = Date()
    ) {
        self.deck = deck
        self.variants = variants
        self.matchCountsByVariantID = matchCountsByVariantID
        self.now = now
    }
}

/// Decides how the deck's current list maps to a variant snapshot.
///
/// Rules (spec: match tracker per variant):
/// - same content hash as an existing variant: reuse it;
/// - no variants yet: create `v1` silently;
/// - current variant has no matches: silently update its snapshot,
///   keeping id and name (zero friction while there is no history);
/// - current variant has matches and the list changed: propose a new
///   variant named from the diff, never mutate the played snapshot.
public struct ResolveDeckVariantUseCase: Sendable {
    public init() {}

    public func execute(_ input: DeckVariantResolutionInput) -> DeckVariantResolution {
        let entries = DeckVariant.entries(for: input.deck)
        let hash = DeckVariant.contentHash(for: entries)
        let deckVariants = input.variants.filter { $0.deckID == input.deck.id }

        if let existing = deckVariants.first(where: { $0.contentHash == hash }) {
            var variant = existing
            variant.isCurrent = true
            variant.archivedAt = nil
            return .reuse(variant)
        }

        let current = deckVariants.first(where: { $0.isCurrent && !$0.isArchived })
            ?? deckVariants.filter { !$0.isArchived }
                .sorted { $0.createdAt > $1.createdAt }.first

        guard let current else {
            return .saveSilently(DeckVariant(
                deckID: input.deck.id,
                name: "v1",
                createdAt: input.now,
                entries: entries,
                isCurrent: true
            ))
        }

        let matchCount = input.matchCountsByVariantID[current.id] ?? 0
        if matchCount == 0 {
            var updated = DeckVariant(
                id: current.id,
                deckID: current.deckID,
                name: current.name,
                notes: current.notes,
                createdAt: current.createdAt,
                entries: entries,
                parentVariantID: current.parentVariantID,
                archivedAt: nil,
                isCurrent: true
            )
            updated.isCurrent = true
            return .saveSilently(updated)
        }

        let diff = DeckVariant.diff(from: current.entries, to: entries)
        let proposal = DeckVariantProposal(
            deckID: input.deck.id,
            suggestedName: Self.suggestedName(
                version: deckVariants.count + 1,
                diff: diff
            ),
            entries: entries,
            parentVariantID: current.id,
            diff: diff
        )
        return .proposalNeeded(proposal)
    }

    /// `v4 · +1 boss-orders, -1 ultra-ball`, capped so the name stays short.
    static func suggestedName(version: Int, diff: [DeckVariantDiffEntry]) -> String {
        let parts = diff.prefix(3).map { entry -> String in
            let sign = entry.quantityDelta > 0 ? "+" : ""
            return "\(sign)\(entry.quantityDelta) \(entry.deckLimitID)"
        }
        guard !parts.isEmpty else { return "v\(version)" }
        return "v\(version) · " + parts.joined(separator: ", ")
    }
}
