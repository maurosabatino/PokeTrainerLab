import Foundation

/// Subjective evaluation of a matchup against a given opponent archetype.
/// Drives the per-deck "matchup spread" view in the app.
public enum MatchupAssessment: String, Sendable, Hashable, Codable, CaseIterable {
    case autoloss
    case unfavored
    case even
    case favored
    case autowin

    /// Numeric score in [0, 1]. Used by aggregation logic to highlight skewed
    /// metas (e.g. a deck with mostly `unfavored` matchups).
    public var score: Double {
        switch self {
        case .autoloss: 0.0
        case .unfavored: 0.25
        case .even: 0.5
        case .favored: 0.75
        case .autowin: 1.0
        }
    }
}

/// One row of the matchup matrix: deck × opponent archetype → assessment.
public struct MatchupEntry: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let deckID: Deck.ID
    public let opponentArchetype: DeckArchetype
    public var assessment: MatchupAssessment
    public var notes: String?
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        deckID: Deck.ID,
        opponentArchetype: DeckArchetype,
        assessment: MatchupAssessment,
        notes: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.deckID = deckID
        self.opponentArchetype = opponentArchetype
        self.assessment = assessment
        self.notes = notes
        self.updatedAt = updatedAt
    }
}

/// Aggregated matchup snapshot for a deck. Computed from `MatchupEntry`s.
public struct DeckMatchupMatrix: Sendable, Hashable, Codable {
    public let deckID: Deck.ID
    public let entries: [MatchupEntry]

    public init(deckID: Deck.ID, entries: [MatchupEntry]) {
        self.deckID = deckID
        self.entries = entries
    }

    /// Simple weighted average of assessment scores. `nil` when the matrix is empty.
    public var averageAssessmentScore: Double? {
        guard !entries.isEmpty else { return nil }
        let total = entries.reduce(0.0) { $0 + $1.assessment.score }
        return total / Double(entries.count)
    }

    public var unfavorableCount: Int {
        entries.filter { $0.assessment == .autoloss || $0.assessment == .unfavored }.count
    }

    public var favorableCount: Int {
        entries.filter { $0.assessment == .autowin || $0.assessment == .favored }.count
    }
}
