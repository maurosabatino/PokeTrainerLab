import Foundation

/// Gauntlet coverage for one exact deck variant. Only matches recorded
/// with that variant count: results with an older list say nothing about
/// the list under test. When `variantID` is `nil` (no variant resolved
/// yet) all of the deck's matches count, and the UI must say so.
public struct ComputeGauntletCoverageUseCase: Sendable {
    public init() {}

    public func execute(
        targets: [GauntletTarget],
        matches: [MatchRecord],
        deckID: Deck.ID,
        variantID: DeckVariant.ID?
    ) -> [GauntletCoverage] {
        let relevant = matches.filter { match in
            match.deckID == deckID && (variantID == nil || match.deckVariantID == variantID)
        }
        var recordsByArchetype: [String: MatchStatistics] = [:]
        for match in relevant {
            let key = match.opponentArchetype.normalized
            let current = recordsByArchetype[key] ?? .empty
            recordsByArchetype[key] = MatchStatistics(
                wins: current.wins + (match.outcome == .win ? 1 : 0),
                losses: current.losses + (match.outcome == .loss ? 1 : 0),
                ties: current.ties + (match.outcome == .tie ? 1 : 0)
            )
        }
        return targets
            .filter { $0.deckID == deckID && !$0.normalizedArchetype.isEmpty }
            .map { target in
                GauntletCoverage(
                    target: target,
                    record: recordsByArchetype[target.normalizedArchetype] ?? .empty
                )
            }
            .sorted { lhs, rhs in
                if lhs.priorityScore != rhs.priorityScore {
                    return lhs.priorityScore > rhs.priorityScore
                }
                if lhs.remainingGames != rhs.remainingGames {
                    return lhs.remainingGames > rhs.remainingGames
                }
                return lhs.target.normalizedArchetype < rhs.target.normalizedArchetype
            }
    }
}
