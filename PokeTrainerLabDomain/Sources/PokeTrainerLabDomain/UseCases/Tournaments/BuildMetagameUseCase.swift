import Foundation

public struct MetagameArchetype: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let players: Int
    public let record: MatchStatistics

    public var winRate: Double? {
        record.totalMatches > 0 ? record.winRate : nil
    }
}

public struct MetagameSnapshot: Sendable {
    public let archetypes: [MetagameArchetype]
    public let players: Int
    public let eventCount: Int
    public let requestedEvents: Int
    public let dateRange: ClosedRange<Date>?

    public func share(players count: Int) -> Double {
        players > 0 ? Double(count) / Double(players) : 0
    }

    /// Shares use all sampled players, including players with no classification.
    public func comparison(entries: [MatchupEntry]) -> [MatchupAssessment: Int] {
        let assessmentByName = Dictionary(
            entries.map { ($0.opponentArchetype.normalized, $0.assessment) },
            uniquingKeysWith: { first, _ in first }
        )
        var counts: [MatchupAssessment: Int] = [:]
        for archetype in archetypes {
            guard let assessment = assessmentByName[archetype.name.normalizedForSearch] else { continue }
            counts[assessment, default: 0] += archetype.players
        }
        return counts
    }
}

public struct BuildMetagameUseCase: Sendable {
    public init() {}

    public func execute(
        samples: [(event: Tournament, standings: [TournamentStanding])], requestedEvents: Int
    ) -> MetagameSnapshot {
        let standings = samples.flatMap(\.standings)
        var groups: [String: [TournamentStanding]] = [:]
        for player in standings {
            guard let id = player.archetypeID, let name = player.archetypeName,
                  !id.isEmpty, !name.isEmpty else { continue }
            groups[id, default: []].append(player)
        }
        let archetypes = groups.compactMap { id, group -> MetagameArchetype? in
            guard let name = group.first?.archetypeName else { return nil }
            let record = group.compactMap(\.record).reduce(MatchStatistics.empty) {
                MatchStatistics(wins: $0.wins + $1.wins, losses: $0.losses + $1.losses, ties: $0.ties + $1.ties)
            }
            return MetagameArchetype(id: id, name: name, players: group.count, record: record)
        }.sorted {
            if $0.players != $1.players { return $0.players > $1.players }
            return ($0.name, $0.id) < ($1.name, $1.id)
        }
        let dates = samples.map(\.event.date).sorted()
        let dateRange = dates.first.map { first in first...(dates.last ?? first) }
        return MetagameSnapshot(
            archetypes: archetypes, players: standings.count, eventCount: samples.count,
            requestedEvents: requestedEvents, dateRange: dateRange
        )
    }
}
