import Foundation

/// Outcome of a single match recorded by the player.
public enum MatchOutcome: String, Sendable, Hashable, Codable, CaseIterable {
    case win
    case loss
    case tie

    public var scoreContribution: Double {
        switch self {
        case .win: 1.0
        case .tie: 0.5
        case .loss: 0.0
        }
    }
}

/// Free-form archetype label (e.g. "Charizard ex", "Gardevoir ex / Munkidori").
/// Stored as a string because archetype taxonomies evolve faster than enums.
public struct DeckArchetype: Sendable, Hashable, Codable {
    public let name: String

    public init(name: String) {
        self.name = name
    }

    public var normalized: String {
        name.normalizedForSearch
    }
}

/// Single recorded match between the user's deck and an opponent's archetype.
public struct MatchRecord: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    /// The player's deck used for this match. Optional because legacy records
    /// may not link back to a current deck (e.g. imported from older notes).
    public let deckID: Deck.ID?
    /// Variant snapshot actually played. Optional for legacy records that
    /// predate variant tracking; they are assigned to the deck's current
    /// variant on first load after the upgrade.
    public let deckVariantID: DeckVariant.ID?
    public let opponentArchetype: DeckArchetype
    public let outcome: MatchOutcome
    public let event: String?
    public let format: DeckFormat
    public let playedAt: Date
    /// Whether the player went first, when known. Never invented: `nil`
    /// when the source (manual entry, battle log) does not say.
    public let wentFirst: Bool?
    public let notes: String?
    public let battleLog: String?
    /// Hash of the normalized battle log, for duplicate detection. Optional
    /// for records saved before it existed; `effectiveBattleLogHash`
    /// recomputes it from the stored log text.
    public let battleLogHash: String?

    public init(
        id: UUID = UUID(),
        deckID: Deck.ID?,
        deckVariantID: DeckVariant.ID? = nil,
        opponentArchetype: DeckArchetype,
        outcome: MatchOutcome,
        event: String? = nil,
        format: DeckFormat = .standard,
        playedAt: Date = Date(),
        wentFirst: Bool? = nil,
        notes: String? = nil,
        battleLog: String? = nil,
        battleLogHash: String? = nil
    ) {
        self.id = id
        self.deckID = deckID
        self.deckVariantID = deckVariantID
        self.opponentArchetype = opponentArchetype
        self.outcome = outcome
        self.event = event
        self.format = format
        self.playedAt = playedAt
        self.wentFirst = wentFirst
        self.notes = notes
        self.battleLog = battleLog
        self.battleLogHash = battleLogHash
    }

    public var effectiveBattleLogHash: String? {
        if let battleLogHash { return battleLogHash }
        guard let battleLog, !battleLog.isEmpty else { return nil }
        return ParseMatchLogUseCase.logHash(for: battleLog)
    }

    /// Copy linked to a variant, used when migrating legacy records.
    public func assigningVariant(_ variantID: DeckVariant.ID?) -> MatchRecord {
        MatchRecord(
            id: id,
            deckID: deckID,
            deckVariantID: variantID,
            opponentArchetype: opponentArchetype,
            outcome: outcome,
            event: event,
            format: format,
            playedAt: playedAt,
            wentFirst: wentFirst,
            notes: notes,
            battleLog: battleLog,
            battleLogHash: battleLogHash
        )
    }
}
