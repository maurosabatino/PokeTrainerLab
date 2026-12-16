import Foundation

public struct Tournament: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let date: Date
    public let players: Int

    public init(id: String, name: String, date: Date, players: Int) {
        self.id = id
        self.name = name
        self.date = date
        self.players = players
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
