import Foundation

/// Personal standings: win 3, draw 1, loss 0, bye 3 (as a win).
/// Tiebreakers, in order and declared in the UI: points, wins,
/// head-to-head points among the tied players (when they actually met),
/// then alphabetical by name so the order is always deterministic.
/// No opponent-win-percentage is computed: with hand-entered rounds it
/// would look official while resting on incomplete data.
public struct ComputePersonalStandingsUseCase: Sendable {
    public init() {}

    private struct Tally {
        var wins = 0
        var draws = 0
        var losses = 0
        var byes = 0
        var points: Int { wins * 3 + draws }
    }

    public func execute(tournament: PersonalTournament) -> [PersonalStanding] {
        var tallies: [UUID: Tally] = [:]
        for player in tournament.players { tallies[player.id] = Tally() }
        let matches = tournament.rounds.flatMap(\.matches)
        for match in matches {
            apply(match, to: &tallies)
        }
        let base = tournament.players.map { player in
            (player: player, tally: tallies[player.id] ?? Tally())
        }
        // Head-to-head is computed per tie group (same points and wins).
        var headToHead: [UUID: Int] = [:]
        let groups = Dictionary(grouping: base) { "\($0.tally.points)-\($0.tally.wins)" }
        for group in groups.values where group.count > 1 {
            let tiedIDs = Set(group.map(\.player.id))
            for match in matches {
                guard let opponentB = match.playerBID,
                      tiedIDs.contains(match.playerAID), tiedIDs.contains(opponentB) else { continue }
                switch match.outcome {
                case .playerAWins: headToHead[match.playerAID, default: 0] += 3
                case .playerBWins: headToHead[opponentB, default: 0] += 3
                case .draw:
                    headToHead[match.playerAID, default: 0] += 1
                    headToHead[opponentB, default: 0] += 1
                case .bye: break
                }
            }
        }
        return base
            .map { entry in
                PersonalStanding(
                    player: entry.player,
                    wins: entry.tally.wins,
                    draws: entry.tally.draws,
                    losses: entry.tally.losses,
                    byes: entry.tally.byes,
                    points: entry.tally.points,
                    headToHeadPoints: headToHead[entry.player.id] ?? 0
                )
            }
            .sorted(by: Self.isOrderedBefore)
    }

    private static func isOrderedBefore(_ lhs: PersonalStanding, _ rhs: PersonalStanding) -> Bool {
        if lhs.points != rhs.points { return lhs.points > rhs.points }
        if lhs.wins != rhs.wins { return lhs.wins > rhs.wins }
        if lhs.headToHeadPoints != rhs.headToHeadPoints {
            return lhs.headToHeadPoints > rhs.headToHeadPoints
        }
        let lhsName = lhs.player.name.lowercased()
        let rhsName = rhs.player.name.lowercased()
        if lhsName != rhsName { return lhsName < rhsName }
        return lhs.player.id.uuidString < rhs.player.id.uuidString
    }

    private func apply(_ match: PersonalTournamentMatch, to tallies: inout [UUID: Tally]) {
        guard tallies[match.playerAID] != nil else { return }
        switch match.outcome {
        case .bye:
            tallies[match.playerAID]?.wins += 1
            tallies[match.playerAID]?.byes += 1
        case .playerAWins:
            guard let opponent = match.playerBID, tallies[opponent] != nil else { return }
            tallies[match.playerAID]?.wins += 1
            tallies[opponent]?.losses += 1
        case .playerBWins:
            guard let opponent = match.playerBID, tallies[opponent] != nil else { return }
            tallies[opponent]?.wins += 1
            tallies[match.playerAID]?.losses += 1
        case .draw:
            guard let opponent = match.playerBID, tallies[opponent] != nil else { return }
            tallies[match.playerAID]?.draws += 1
            tallies[opponent]?.draws += 1
        }
    }
}
