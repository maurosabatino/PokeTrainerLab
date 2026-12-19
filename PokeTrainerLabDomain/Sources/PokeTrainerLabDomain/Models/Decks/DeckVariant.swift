import Foundation

/// One line of a deck variant snapshot: functional card identity plus copies.
/// Keyed by `deckLimitID` because statistics care about what the card does in
/// the deck, not which printing was sleeved.
public struct DeckVariantEntry: Sendable, Hashable, Codable {
    public let deckLimitID: String
    public let quantity: Int

    public init(deckLimitID: String, quantity: Int) {
        self.deckLimitID = deckLimitID
        self.quantity = quantity
    }
}

/// Difference of one card between two variant snapshots.
/// Positive `quantityDelta` means copies were added.
public struct DeckVariantDiffEntry: Sendable, Hashable, Codable {
    public let deckLimitID: String
    public let quantityDelta: Int

    public init(deckLimitID: String, quantityDelta: Int) {
        self.deckLimitID = deckLimitID
        self.quantityDelta = quantityDelta
    }
}

/// Immutable snapshot of a deck list at the moment it was played.
///
/// A variant that has recorded matches is never edited: changing a card
/// produces a new variant, so statistics always describe a real list.
/// Name and notes are metadata and stay editable; archiving is soft.
public struct DeckVariant: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let deckID: Deck.ID
    public var name: String
    public var notes: String?
    public let createdAt: Date
    public let entries: [DeckVariantEntry]
    public let contentHash: String
    public let parentVariantID: UUID?
    public var archivedAt: Date?
    /// Exactly one non-archived variant per deck is current: the list the
    /// deck builder currently holds, used as default for new matches.
    public var isCurrent: Bool

    public init(
        id: UUID = UUID(),
        deckID: Deck.ID,
        name: String,
        notes: String? = nil,
        createdAt: Date = Date(),
        entries: [DeckVariantEntry],
        parentVariantID: UUID? = nil,
        archivedAt: Date? = nil,
        isCurrent: Bool = true
    ) {
        self.id = id
        self.deckID = deckID
        self.name = name
        self.notes = notes
        self.createdAt = createdAt
        self.entries = Self.normalized(entries)
        self.contentHash = Self.contentHash(for: entries)
        self.parentVariantID = parentVariantID
        self.archivedAt = archivedAt
        self.isCurrent = isCurrent
    }

    public var isArchived: Bool { archivedAt != nil }

    public var totalCardsCount: Int {
        Int.saturatedSum(entries.map(\.quantity))
    }

    /// Snapshot entries for a deck, aggregated by `deckLimitID` so equivalent
    /// printings of the same card count as one line.
    public static func entries(for deck: Deck) -> [DeckVariantEntry] {
        var quantities: [String: Int] = [:]
        for card in deck.cards where card.quantity > 0 {
            quantities[card.deckLimitID, default: 0] =
                quantities[card.deckLimitID, default: 0].saturatedAdding(card.quantity)
        }
        return normalized(quantities.map { DeckVariantEntry(deckLimitID: $0.key, quantity: $0.value) })
    }

    public static func contentHash(for deck: Deck) -> String {
        contentHash(for: entries(for: deck))
    }

    /// Deterministic FNV-1a hash of the normalized entries. Not cryptographic:
    /// it only has to recognize "same list" across launches and devices.
    public static func contentHash(for entries: [DeckVariantEntry]) -> String {
        let canonical = normalized(entries)
            .map { "\($0.deckLimitID)=\($0.quantity)" }
            .joined(separator: ";")
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in canonical.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(format: "%016llx", hash)
    }

    /// Card-by-card difference from `other` to this variant, sorted by id.
    public func diff(from other: DeckVariant) -> [DeckVariantDiffEntry] {
        Self.diff(from: other.entries, to: entries)
    }

    public static func diff(
        from oldEntries: [DeckVariantEntry],
        to newEntries: [DeckVariantEntry]
    ) -> [DeckVariantDiffEntry] {
        var quantities: [String: Int] = [:]
        for entry in normalized(oldEntries) {
            quantities[entry.deckLimitID, default: 0] =
                quantities[entry.deckLimitID, default: 0].saturatedAdding(-entry.quantity)
        }
        for entry in normalized(newEntries) {
            quantities[entry.deckLimitID, default: 0] =
                quantities[entry.deckLimitID, default: 0].saturatedAdding(entry.quantity)
        }
        return quantities
            .filter { $0.value != 0 }
            .map { DeckVariantDiffEntry(deckLimitID: $0.key, quantityDelta: $0.value) }
            .sorted { $0.deckLimitID < $1.deckLimitID }
    }

    private static func normalized(_ entries: [DeckVariantEntry]) -> [DeckVariantEntry] {
        var quantities: [String: Int] = [:]
        for entry in entries where entry.quantity > 0 {
            quantities[entry.deckLimitID, default: 0] =
                quantities[entry.deckLimitID, default: 0].saturatedAdding(entry.quantity)
        }
        return quantities
            .map { DeckVariantEntry(deckLimitID: $0.key, quantity: $0.value) }
            .sorted { $0.deckLimitID < $1.deckLimitID }
    }
}
