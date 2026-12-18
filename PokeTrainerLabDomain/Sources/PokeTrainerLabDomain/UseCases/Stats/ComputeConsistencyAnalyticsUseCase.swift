import Foundation

/// A rate that always carries its denominator, so the UI can never show a
/// percentage without its sample size.
public struct RateMetric: Sendable, Equatable {
    public let numerator: Int
    public let denominator: Int

    public init(numerator: Int, denominator: Int) {
        self.numerator = numerator
        self.denominator = denominator
    }

    public var value: Double? {
        denominator > 0 ? Double(numerator) / Double(denominator) : nil
    }
}

/// An average that always carries how many observations produced it.
public struct AverageMetric: Sendable, Equatable {
    public let total: Double
    public let count: Int

    public init(total: Double, count: Int) {
        self.total = total
        self.count = count
    }

    public var value: Double? {
        let sampleCount = count
        return sampleCount > 0 ? total / Double(sampleCount) : nil
    }
}

public struct OpeningActiveStatistics: Sendable, Equatable, Identifiable {
    public let pokemon: String
    public let statistics: MatchStatistics

    public var id: String { pokemon }

    public init(pokemon: String, statistics: MatchStatistics) {
        self.pokemon = pokemon
        self.statistics = statistics
    }
}

/// Consistency aggregates derived only from recorded battle logs. "Dead
/// hand" is not observable in a log, so it is not reported; the closest
/// honest proxies are mulligans and an empty Bench after setup, labeled as
/// such. Matches without a log, or whose log does not identify the user
/// player, are counted as excluded instead of silently dropped.
public struct ConsistencyAnalytics: Sendable, Equatable {
    public let analyzedMatches: Int
    public let excludedMatches: Int
    public let record: MatchStatistics
    /// Matches where the user took at least one mulligan.
    public let mulliganRate: RateMetric
    public let averageMulligans: AverageMetric
    /// Matches with at least one Pokémon on the Bench after setup.
    public let benchSetupRate: RateMetric
    /// Matches starting with only the Active Pokémon (empty Bench).
    public let loneActiveRate: RateMetric
    public let averageBenchAtSetup: AverageMetric
    public let wentFirstRate: RateMetric
    /// Matches where the user took the first Prize of the game, among
    /// matches where at least one Prize was taken by either player.
    public let firstPrizeRate: RateMetric
    public let averageFirstPrizeTurn: AverageMetric
    public let averagePrizesTaken: AverageMetric
    public let averagePrizesConceded: AverageMetric
    public let averageTurnsPlayed: AverageMetric
    /// Record split by the Pokémon started in the Active Spot, most
    /// frequent first. Small samples stay visible with their n.
    public let openingActive: [OpeningActiveStatistics]

    public init(
        analyzedMatches: Int, excludedMatches: Int, record: MatchStatistics,
        mulliganRate: RateMetric, averageMulligans: AverageMetric,
        benchSetupRate: RateMetric, loneActiveRate: RateMetric,
        averageBenchAtSetup: AverageMetric, wentFirstRate: RateMetric,
        firstPrizeRate: RateMetric, averageFirstPrizeTurn: AverageMetric,
        averagePrizesTaken: AverageMetric, averagePrizesConceded: AverageMetric,
        averageTurnsPlayed: AverageMetric, openingActive: [OpeningActiveStatistics]
    ) {
        self.analyzedMatches = analyzedMatches
        self.excludedMatches = excludedMatches
        self.record = record
        self.mulliganRate = mulliganRate
        self.averageMulligans = averageMulligans
        self.benchSetupRate = benchSetupRate
        self.loneActiveRate = loneActiveRate
        self.averageBenchAtSetup = averageBenchAtSetup
        self.wentFirstRate = wentFirstRate
        self.firstPrizeRate = firstPrizeRate
        self.averageFirstPrizeTurn = averageFirstPrizeTurn
        self.averagePrizesTaken = averagePrizesTaken
        self.averagePrizesConceded = averagePrizesConceded
        self.averageTurnsPlayed = averageTurnsPlayed
        self.openingActive = openingActive
    }
}

public struct ComputeConsistencyAnalyticsUseCase: Sendable {
    private let parser = ParseMatchLogUseCase()

    public init() {}

    public func execute(matches: [MatchRecord]) -> ConsistencyAnalytics {
        var analyzed: [(match: MatchRecord, user: BattleLogPlayerSummary, opponent: BattleLogPlayerSummary?)] = []
        var excluded = 0
        for match in matches {
            guard let log = match.battleLog, !log.isEmpty else {
                excluded += 1
                continue
            }
            let analysis = parser.execute(log).analysis
            guard analysis.hasSetup, let user = analysis.userSummary else {
                excluded += 1
                continue
            }
            analyzed.append((match, user, analysis.opponentSummary))
        }

        let count = analyzed.count
        var wins = 0, losses = 0, ties = 0
        var mulliganMatches = 0, mulligans = 0
        var benchSetup = 0, loneActive = 0, benchTotal = 0
        var wentFirst = 0, wentFirstKnown = 0
        var firstPrize = 0, prizeMatches = 0
        var firstPrizeTurnTotal = 0.0, firstPrizeTurnCount = 0
        var prizesTaken = 0.0, prizesConceded = 0.0, concededCount = 0
        var turnsTotal = 0.0, turnsCount = 0
        var opening: [String: MatchStatistics] = [:]

        for entry in analyzed {
            switch entry.match.outcome {
            case .win: wins += 1
            case .loss: losses += 1
            case .tie: ties += 1
            }
            let setup = entry.user.setup
            if setup.mulligans > 0 { mulliganMatches += 1 }
            mulligans += setup.mulligans
            if setup.benchPokemon.isEmpty {
                loneActive += 1
            } else {
                benchSetup += 1
            }
            benchTotal += setup.benchPokemon.count
            if let first = entry.user.wentFirst {
                wentFirstKnown += 1
                if first { wentFirst += 1 }
            }
            let opponentPrizes = entry.opponent?.prizesTaken ?? 0
            if entry.user.prizesTaken > 0 || opponentPrizes > 0 {
                prizeMatches += 1
                if Self.tookFirstPrize(user: entry.user, opponent: entry.opponent) {
                    firstPrize += 1
                }
            }
            if let turn = entry.user.firstPrizeTurn {
                firstPrizeTurnTotal += Double(turn)
                firstPrizeTurnCount += 1
            }
            prizesTaken += Double(entry.user.prizesTaken)
            if entry.opponent != nil {
                prizesConceded += Double(opponentPrizes)
                concededCount += 1
            }
            if entry.user.turnsPlayed > 0 {
                turnsTotal += Double(entry.user.turnsPlayed)
                turnsCount += 1
            }
            if let active = setup.activePokemon {
                let current = opening[active] ?? .empty
                opening[active] = MatchStatistics(
                    wins: current.wins + (entry.match.outcome == .win ? 1 : 0),
                    losses: current.losses + (entry.match.outcome == .loss ? 1 : 0),
                    ties: current.ties + (entry.match.outcome == .tie ? 1 : 0)
                )
            }
        }

        let openingActive = opening
            .map { OpeningActiveStatistics(pokemon: $0.key, statistics: $0.value) }
            .sorted {
                if $0.statistics.totalMatches != $1.statistics.totalMatches {
                    return $0.statistics.totalMatches > $1.statistics.totalMatches
                }
                return $0.pokemon < $1.pokemon
            }

        return ConsistencyAnalytics(
            analyzedMatches: count,
            excludedMatches: excluded,
            record: MatchStatistics(wins: wins, losses: losses, ties: ties),
            mulliganRate: RateMetric(numerator: mulliganMatches, denominator: count),
            averageMulligans: AverageMetric(total: Double(mulligans), count: count),
            benchSetupRate: RateMetric(numerator: benchSetup, denominator: count),
            loneActiveRate: RateMetric(numerator: loneActive, denominator: count),
            averageBenchAtSetup: AverageMetric(total: Double(benchTotal), count: count),
            wentFirstRate: RateMetric(numerator: wentFirst, denominator: wentFirstKnown),
            firstPrizeRate: RateMetric(numerator: firstPrize, denominator: prizeMatches),
            averageFirstPrizeTurn: AverageMetric(total: firstPrizeTurnTotal, count: firstPrizeTurnCount),
            averagePrizesTaken: AverageMetric(total: prizesTaken, count: count),
            averagePrizesConceded: AverageMetric(total: prizesConceded, count: concededCount),
            averageTurnsPlayed: AverageMetric(total: turnsTotal, count: turnsCount),
            openingActive: openingActive
        )
    }

    /// First Prize of the game, comparing each player's first Prize turn.
    /// The player who went first plays turn N before the other player's
    /// turn N, so equal turn numbers go to whoever went first. When turn
    /// order or explicit numbers are missing, only an outright earlier
    /// turn (or the only Prize taken) counts.
    private static func tookFirstPrize(
        user: BattleLogPlayerSummary, opponent: BattleLogPlayerSummary?
    ) -> Bool {
        guard user.prizesTaken > 0 else { return false }
        guard let opponent, opponent.prizesTaken > 0 else { return true }
        guard let userTurn = user.firstPrizeTurn, let opponentTurn = opponent.firstPrizeTurn else {
            return false
        }
        if userTurn != opponentTurn { return userTurn < opponentTurn }
        return user.wentFirst == true
    }
}
