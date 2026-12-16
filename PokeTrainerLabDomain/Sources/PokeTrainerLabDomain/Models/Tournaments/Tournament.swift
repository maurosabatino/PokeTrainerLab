import Foundation

/// Formats the public Limitless Play API exposes for PTCG tournaments
/// (verified against its `/games` endpoint, 2026-12-16). PTCG has no
/// Limited format there, so it is not offered.
public enum TournamentFormat: String, Sendable, Hashable, CaseIterable {
    case standard
    case expanded
    case gymLeaderChallenge

    /// Format identifier used by the Limitless Play API.
    public var apiID: String {
        switch self {
        case .standard: "STANDARD"
        case .expanded: "EXPANDED"
        case .gymLeaderChallenge: "GLC"
        }
    }

    public init?(apiID: String) {
        guard let match = Self.allCases.first(where: { $0.apiID == apiID }) else { return nil }
        self = match
    }
}

public struct Tournament: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let date: Date
    public let players: Int
    public let format: TournamentFormat

    public init(id: String, name: String, date: Date, players: Int, format: TournamentFormat = .standard) {
        self.id = id
        self.name = name
        self.date = date
        self.players = players
        self.format = format
    }
}

public struct TournamentStanding: Sendable, Hashable, Identifiable {
    public let id: String
    public let playerName: String
    public let placing: Int?
    public let archetypeID: String?
    public let archetypeName: String?
    public let record: MatchStatistics?
    public let decklist: [DeckImportLine]

    public init(
        id: String, playerName: String, placing: Int?, archetypeID: String?,
        archetypeName: String?, record: MatchStatistics?, decklist: [DeckImportLine] = []
    ) {
        self.id = id
        self.playerName = playerName
        self.placing = placing
        self.archetypeID = archetypeID
        self.archetypeName = archetypeName
        self.record = record
        self.decklist = decklist
    }
}

public struct TournamentPage: Sendable {
    public let events: [Tournament]
    public let hasMore: Bool

    public init(events: [Tournament], hasMore: Bool) {
        self.events = events
        self.hasMore = hasMore
    }
}
