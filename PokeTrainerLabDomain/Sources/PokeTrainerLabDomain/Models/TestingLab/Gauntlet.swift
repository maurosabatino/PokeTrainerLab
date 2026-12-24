import Foundation

/// Where a gauntlet target came from. `meta` targets carry the archetype
/// share observed in the sampled Limitless events at curation time; the
/// share is a dated observation, never refreshed silently.
public enum GauntletTargetSource: String, Sendable, Hashable, Codable {
    case manual
    case meta
}

/// One curated opponent archetype to test a deck against, with the number
/// of games the player wants against it. Coverage is computed per exact
/// deck variant (see `ComputeGauntletCoverageUseCase`): changing the list
/// starts coverage over, which is the point of testing a variant.
public struct GauntletTarget: Sendable, Hashable, Identifiable, Codable {
    public static let targetGamesRange = 1...99

    public let id: UUID
    public let deckID: Deck.ID
    public var archetypeName: String
    public var targetGames: Int
    /// Observed meta share in percent (0...100) when seeded from a meta
    /// sample; `nil` for manual targets. Declared, never invented.
    public var metaSharePercent: Double?
    public var source: GauntletTargetSource
    /// Optional label of the reference list to test against (e.g. the
    /// published list the player sleeved up). Free text, local only.
    public var referenceListLabel: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        deckID: Deck.ID,
        archetypeName: String,
        targetGames: Int = 5,
        metaSharePercent: Double? = nil,
        source: GauntletTargetSource = .manual,
        referenceListLabel: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.deckID = deckID
        self.archetypeName = archetypeName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.targetGames = min(max(targetGames, Self.targetGamesRange.lowerBound), Self.targetGamesRange.upperBound)
        self.metaSharePercent = metaSharePercent.map { min(max($0, 0), 100) }
        self.source = source
        self.referenceListLabel = referenceListLabel
        self.createdAt = createdAt
    }

    public var normalizedArchetype: String { archetypeName.normalizedForSearch }

    /// Rebuilt through `init` so values decoded from storage (which bypass
    /// clamping) are sanitized before use.
    public var sanitized: GauntletTarget {
        GauntletTarget(
            id: id, deckID: deckID, archetypeName: archetypeName,
            targetGames: targetGames, metaSharePercent: metaSharePercent,
            source: source, referenceListLabel: referenceListLabel, createdAt: createdAt
        )
    }
}

/// Coverage of one gauntlet target for the exact variant under test.
public struct GauntletCoverage: Sendable, Hashable, Identifiable {
    public let target: GauntletTarget
    public let record: MatchStatistics

    public init(target: GauntletTarget, record: MatchStatistics) {
        self.target = target
        self.record = record
    }

    public var id: UUID { target.id }
    public var playedGames: Int { record.totalMatches }
    public var remainingGames: Int { max(0, target.targetGames - playedGames) }
    public var isCovered: Bool { remainingGames == 0 }

    /// Played / target, capped at 1. Extra games beyond the target stay
    /// visible in `playedGames`; they do not inflate coverage.
    public var coverageFraction: Double {
        guard target.targetGames > 0 else { return 0 }
        return min(1, Double(playedGames) / Double(target.targetGames))
    }

    /// Descriptive ordering key, not a verdict: targets that are both
    /// common in the sampled meta and still untested sort first, and few
    /// played games (high uncertainty) raise priority. Manual targets
    /// without a share get a neutral weight of 1 percent so they are
    /// ordered by coverage alone. Covered targets score 0.
    public var priorityScore: Double {
        guard !isCovered else { return 0 }
        let shareWeight = target.metaSharePercent ?? 1
        let untestedFraction = Double(remainingGames) / Double(max(1, target.targetGames))
        let uncertainty = 1 / (1 + Double(playedGames))
        return shareWeight * untestedFraction * (0.5 + uncertainty)
    }
}
