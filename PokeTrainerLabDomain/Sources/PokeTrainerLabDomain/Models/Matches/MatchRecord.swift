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
    public let opponentArchetype: DeckArchetype
    public let outcome: MatchOutcome
    public let event: String?
    public let format: DeckFormat
    public let playedAt: Date
    public let notes: String?
    public let battleLog: String?

    public init(
        id: UUID = UUID(),
        deckID: Deck.ID?,
        opponentArchetype: DeckArchetype,
        outcome: MatchOutcome,
        event: String? = nil,
        format: DeckFormat = .standard,
        playedAt: Date = Date(),
        notes: String? = nil,
        battleLog: String? = nil
    ) {
        self.id = id
        self.deckID = deckID
        self.opponentArchetype = opponentArchetype
        self.outcome = outcome
        self.event = event
        self.format = format
        self.playedAt = playedAt
        self.notes = notes
        self.battleLog = battleLog
    }
}
