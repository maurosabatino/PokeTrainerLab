import Foundation

/// Aggregates one deck's local competition data into the anonymized
/// `CoachingSnapshot`. Pure and deterministic: same input, same snapshot,
/// so the payload preview the user consents to is exactly what is sent.
public struct BuildCoachingSnapshotUseCase: Sendable {
    private let statistics = ComputeMatchStatisticsUseCase()

    public init() {}

    public func execute(_ input: CoachingSnapshotInput) -> CoachingSnapshot {
        let split = statistics.firstSecondSplit(matches: input.matches)
        return CoachingSnapshot(
            formatName: input.format.displayName,
            overallRecord: statistics.overall(matches: input.matches),
            goingFirstRecord: split.goingFirst,
            goingSecondRecord: split.goingSecond,
            variants: variantSummaries(input),
            matchups: matchupSummaries(input),
            consistency: input.consistency.map(CoachingSnapshot.ConsistencySummary.init),
            meta: metaSummaries(input.meta),
            metaPlayers: input.meta?.players ?? 0,
            metaEvents: input.meta?.eventCount ?? 0
        )
    }

    /// Oldest variant first, labeled by position only. The user's variant
    /// names/notes never enter the snapshot.
    private func variantSummaries(_ input: CoachingSnapshotInput) -> [CoachingSnapshot.VariantSummary] {
        let ordered = input.variants.sorted {
            if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }
        let byID = Dictionary(ordered.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let records = statistics.byVariant(matches: input.matches).entries
        // Payload minimization: at most the 12 most recent variants leave
        // the device; labels keep their original position numbers.
        let visible = Array(ordered.enumerated().suffix(12))
        return visible.map { index, variant in
            let changes = variant.parentVariantID
                .flatMap { byID[$0] }
                .map { variant.diff(from: $0) } ?? []
            return CoachingSnapshot.VariantSummary(
                label: "Variant \(index + 1)",
                isCurrent: variant.isCurrent,
                record: records[variant.id] ?? .empty,
                changesFromParent: changes
            )
        }
    }

    /// Union of archetypes the user assessed and archetypes actually
    /// faced, most-played first (ties alphabetical for determinism).
    private func matchupSummaries(_ input: CoachingSnapshotInput) -> [CoachingSnapshot.MatchupSummary] {
        let records = statistics.byOpponentArchetype(matches: input.matches).entries
        var assessments: [String: MatchupAssessment] = [:]
        var names: [String: String] = [:]
        for entry in input.matchupAssessments {
            let key = entry.opponentArchetype.normalized
            assessments[key] = entry.assessment
            names[key] = entry.opponentArchetype.name
        }
        for archetype in records.keys {
            names[archetype.normalized] = archetype.name
        }
        let summaries = names.map { key, name in
            CoachingSnapshot.MatchupSummary(
                opponentArchetype: name,
                assessment: assessments[key],
                record: records.first { $0.key.normalized == key }?.value ?? .empty
            )
        }
        // Most-played 20 matchups only: the long tail adds payload and
        // identification surface without coaching value.
        return Array(summaries.sorted {
            if $0.record.totalMatches != $1.record.totalMatches {
                return $0.record.totalMatches > $1.record.totalMatches
            }
            return $0.opponentArchetype < $1.opponentArchetype
        }.prefix(20))
    }

    /// Top archetypes only: enough for meta context without shipping the
    /// whole sampled field (and its long tail) to the provider.
    private func metaSummaries(_ meta: MetagameSnapshot?) -> [CoachingSnapshot.MetaSummary] {
        guard let meta else { return [] }
        return meta.archetypes.prefix(10).map { archetype in
            CoachingSnapshot.MetaSummary(
                archetype: archetype.name,
                players: archetype.players,
                share: meta.share(players: archetype.players),
                record: archetype.record
            )
        }
    }
}
