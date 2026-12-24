import Foundation

/// A small personal tournament (league night, prerelease pod) tracked by
/// hand. Deliberately simpler than official standings: no resistance
/// percentages are invented from data the app does not have.
public struct PersonalTournamentPlayer: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public var name: String

    public init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

public enum PersonalMatchOutcome: String, Sendable, Hashable, Codable, CaseIterable {
    case playerAWins
    case playerBWins
    case draw
    /// Player A had no opponent this round. Counts as a win (3 points),
    /// as in official Swiss practice; declared in the UI footer.
    case bye
}

public struct PersonalTournamentMatch: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let playerAID: UUID
    /// `nil` only for a bye.
    public let playerBID: UUID?
    public let outcome: PersonalMatchOutcome

    public init(
        id: UUID = UUID(), playerAID: UUID, playerBID: UUID?, outcome: PersonalMatchOutcome
    ) {
        self.id = id
        self.playerAID = playerAID
        self.playerBID = playerBID
        self.outcome = outcome
    }
}

public struct PersonalTournamentRound: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public var number: Int
    public var matches: [PersonalTournamentMatch]

    public init(id: UUID = UUID(), number: Int, matches: [PersonalTournamentMatch] = []) {
        self.id = id
        self.number = number
        self.matches = matches
    }
}

public struct PersonalTournament: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public var name: String
    public var date: Date
    public var players: [PersonalTournamentPlayer]
    public var rounds: [PersonalTournamentRound]

    public init(
        id: UUID = UUID(), name: String, date: Date = Date(),
        players: [PersonalTournamentPlayer] = [], rounds: [PersonalTournamentRound] = []
    ) {
        self.id = id
        self.name = name
        self.date = date
        self.players = players
        self.rounds = rounds
    }
}

/// One standings row. `headToHeadPoints` is the mini-league score against
/// the other players tied on points+wins; it is only meaningful inside
/// that tie group and is exposed so the UI can explain the order.
public struct PersonalStanding: Sendable, Hashable, Identifiable {
    public var id: UUID { player.id }
    public let player: PersonalTournamentPlayer
    public let wins: Int
    public let draws: Int
    public let losses: Int
    public let byes: Int
    public let points: Int
    public let headToHeadPoints: Int

    public init(
        player: PersonalTournamentPlayer, wins: Int, draws: Int, losses: Int,
        byes: Int, points: Int, headToHeadPoints: Int
    ) {
        self.player = player
        self.wins = wins
        self.draws = draws
        self.losses = losses
        self.byes = byes
        self.points = points
        self.headToHeadPoints = headToHeadPoints
    }
}

public protocol PersonalTournamentRepository: Sendable {
    func personalTournaments() async throws -> [PersonalTournament]
    func save(_ tournament: PersonalTournament) async throws
    func deletePersonalTournament(id: UUID) async throws
}
