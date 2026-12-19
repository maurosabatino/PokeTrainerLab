import Foundation

/// Running / end-of-day summary for a league-day session.
public struct SummarizeLeagueDayUseCase: Sendable {
    public init() {}

    public func execute(session: LeagueDaySession) -> LeagueDaySummary {
        var wins = 0
        var losses = 0
        var ties = 0
        var pending = 0
        var byArchetype: [String: (wins: Int, losses: Int, ties: Int)] = [:]

        for round in session.rounds {
            guard let outcome = round.outcome else {
                pending += 1
                continue
            }
            switch outcome {
            case .win: wins += 1
            case .loss: losses += 1
            case .tie: ties += 1
            }
            let label = round.opponentArchetype.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty else { continue }
            var record = byArchetype[label] ?? (0, 0, 0)
            switch outcome {
            case .win: record.wins += 1
            case .loss: record.losses += 1
            case .tie: record.ties += 1
            }
            byArchetype[label] = record
        }

        let archetypeRecords = byArchetype
            .map {
                LeagueDayArchetypeRecord(
                    archetype: $0.key, wins: $0.value.wins,
                    losses: $0.value.losses, ties: $0.value.ties
                )
            }
            .sorted {
                if $0.played != $1.played { return $0.played > $1.played }
                return $0.archetype < $1.archetype
            }

        return LeagueDaySummary(
            wins: wins, losses: losses, ties: ties,
            pendingRounds: pending, archetypeRecords: archetypeRecords
        )
    }
}

/// Season totals for the manual Championship Points register.
/// Seasons sort by their most recent entry, so the current season
/// (whatever label the player uses) stays on top without the app
/// guessing season boundaries.
public struct ChampionshipPointsTotalsUseCase: Sendable {
    public init() {}

    public func execute(entries: [ChampionshipPointsEntry]) -> [ChampionshipSeasonTotal] {
        var grouped: [String: [ChampionshipPointsEntry]] = [:]
        for entry in entries {
            let season = entry.season.trimmingCharacters(in: .whitespacesAndNewlines)
            grouped[season, default: []].append(entry)
        }
        return grouped
            .map { season, seasonEntries in
                ChampionshipSeasonTotal(
                    season: season,
                    totalPoints: Int.saturatedSum(seasonEntries.map { max(0, $0.points) }),
                    eventCount: seasonEntries.count,
                    bestPlacement: seasonEntries.compactMap(\.placement).min()
                )
            }
            .sorted { lhs, rhs in
                let lhsLatest = grouped[lhs.season]?.map(\.date).max() ?? .distantPast
                let rhsLatest = grouped[rhs.season]?.map(\.date).max() ?? .distantPast
                if lhsLatest != rhsLatest { return lhsLatest > rhsLatest }
                return lhs.season > rhs.season
            }
    }
}

/// How loans change physical availability, per `deckLimitID`.
///
/// Lent-out copies stay owned but are not in hand; borrowed-in copies
/// are in hand but never owned. Availability never goes negative:
/// lending more copies than owned (data entered by hand) clamps at
/// zero instead of inventing a negative pool.
public struct LoanAvailability: Sendable, Hashable {
    public let lentOutByDeckLimitID: [String: Int]
    public let borrowedInByDeckLimitID: [String: Int]

    public init(loans: [CardLoan]) {
        var lentOut: [String: Int] = [:]
        var borrowedIn: [String: Int] = [:]
        for loan in loans where loan.outstandingQuantity > 0 && !loan.deckLimitID.isEmpty {
            switch loan.direction {
            case .lentOut:
                lentOut[loan.deckLimitID] = (lentOut[loan.deckLimitID] ?? 0)
                    .saturatedAdding(loan.outstandingQuantity)
            case .borrowedIn:
                borrowedIn[loan.deckLimitID] = (borrowedIn[loan.deckLimitID] ?? 0)
                    .saturatedAdding(loan.outstandingQuantity)
            }
        }
        lentOutByDeckLimitID = lentOut
        borrowedInByDeckLimitID = borrowedIn
    }

    public func lentOut(deckLimitID: String) -> Int {
        lentOutByDeckLimitID[deckLimitID] ?? 0
    }

    public func borrowedIn(deckLimitID: String) -> Int {
        borrowedInByDeckLimitID[deckLimitID] ?? 0
    }

    /// Copies physically in hand for a card: owned, minus what is lent
    /// out, plus what is borrowed in. Clamped at zero.
    public func available(deckLimitID: String, owned: Int) -> Int {
        let inHand = max(0, owned)
            .saturatedSubtracting(lentOut(deckLimitID: deckLimitID))
            .saturatedAdding(borrowedIn(deckLimitID: deckLimitID))
        return max(0, inHand)
    }
}
