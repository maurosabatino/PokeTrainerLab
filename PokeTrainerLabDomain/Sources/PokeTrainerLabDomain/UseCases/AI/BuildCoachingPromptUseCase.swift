import Foundation

/// The exact texts sent to the provider, built before consent so the
/// preview can show them verbatim. `previewText` is what the UI displays;
/// the provider sends `systemPrompt`/`userPrompt` unchanged.
public struct CoachingPrompt: Sendable, Equatable {
    public let systemPrompt: String
    public let userPrompt: String

    public var previewText: String {
        systemPrompt + "\n\n---\n\n" + userPrompt
    }
}

/// Renders a `CoachingSnapshot` as a deterministic prompt. Numbers always
/// carry their sample size, and the instructions forbid inventing cards
/// or treating small samples as fact — the same honesty rules the app
/// applies to its own statistics UI.
public struct BuildCoachingPromptUseCase: Sendable {
    public init() {}

    /// - Parameter languageCode: BCP-47 code of the answer language
    ///   (the app's current language), e.g. "it".
    public func execute(snapshot: CoachingSnapshot, languageCode: String) -> CoachingPrompt {
        CoachingPrompt(
            systemPrompt: systemPrompt(languageCode: languageCode),
            userPrompt: userPrompt(snapshot)
        )
    }

    private func systemPrompt(languageCode: String) -> String {
        // Language code is interpolated into the prompt: accept only a
        // BCP-47-shaped token, never free text (prompt injection surface).
        let safeLanguage = languageCode.range(
            of: "^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$", options: .regularExpression
        ) != nil ? languageCode : "en"
        return """
        You are a Pokémon TCG competitive coach. Answer in the language \
        with BCP-47 code "\(safeLanguage)".
        Base every claim only on the aggregated data provided: never invent \
        cards, results, or metagame facts, and say when the data is not \
        enough to conclude. Every percentage must cite its sample size (n); \
        treat samples under 10 matches as indicative only.
        Structure the answer as: 1) what the data shows, 2) the two or \
        three most useful changes to test next (list, sequencing, or \
        matchup plan), each with the metric that would confirm or refute \
        it, 3) what to record next to reduce uncertainty. Be concise and \
        concrete; do not repeat the raw data back.
        """
    }

    private func userPrompt(_ snapshot: CoachingSnapshot) -> String {
        var lines: [String] = []
        lines.append("Format: \(snapshot.formatName)")
        lines.append("Overall record: \(record(snapshot.overallRecord))")
        lines.append("Going first: \(record(snapshot.goingFirstRecord))")
        lines.append("Going second: \(record(snapshot.goingSecondRecord))")
        appendVariants(snapshot, to: &lines)
        appendMatchups(snapshot, to: &lines)
        appendConsistency(snapshot, to: &lines)
        appendMeta(snapshot, to: &lines)
        return lines.joined(separator: "\n")
    }

    private func appendVariants(_ snapshot: CoachingSnapshot, to lines: inout [String]) {
        guard !snapshot.variants.isEmpty else { return }
        lines.append("")
        lines.append("Deck variants (anonymized, oldest first):")
        for variant in snapshot.variants {
            let current = variant.isCurrent ? " (current list)" : ""
            lines.append("- \(variant.label)\(current): \(record(variant.record))")
            if !variant.changesFromParent.isEmpty {
                let changes = variant.changesFromParent
                    .map { "\($0.quantityDelta > 0 ? "+" : "")\($0.quantityDelta) \(Self.singleLine($0.deckLimitID))" }
                    .joined(separator: ", ")
                lines.append("  Changes vs parent variant: \(changes)")
            }
        }
    }

    private func appendMatchups(_ snapshot: CoachingSnapshot, to lines: inout [String]) {
        guard !snapshot.matchups.isEmpty else { return }
        lines.append("")
        lines.append("Matchups vs opponent archetypes:")
        for matchup in snapshot.matchups {
            var line = "- \(Self.singleLine(matchup.opponentArchetype)): \(record(matchup.record))"
            if let assessment = matchup.assessment {
                line += ", player assessment: \(assessment.rawValue)"
            }
            lines.append(line)
        }
    }

    private func appendConsistency(_ snapshot: CoachingSnapshot, to lines: inout [String]) {
        guard let consistency = snapshot.consistency, consistency.analyzedMatches > 0 else { return }
        lines.append("")
        lines.append(
            "Consistency from battle logs (\(consistency.analyzedMatches) analyzed, "
                + "\(consistency.excludedMatches) without a usable log):"
        )
        lines.append("- Mulligan rate: \(rate(consistency.mulliganRate)), "
            + "average mulligans: \(average(consistency.averageMulligans))")
        lines.append("- Bench after setup: \(rate(consistency.benchSetupRate)); "
            + "only Active (empty Bench): \(rate(consistency.loneActiveRate))")
        lines.append("- Took first Prize: \(rate(consistency.firstPrizeRate)), "
            + "average first-Prize turn: \(average(consistency.averageFirstPrizeTurn))")
        lines.append("- Average Prizes taken: \(average(consistency.averagePrizesTaken)), "
            + "conceded: \(average(consistency.averagePrizesConceded))")
        for opening in consistency.openingActive.prefix(5) {
            lines.append("- Opening Active \(Self.singleLine(opening.pokemon)): \(record(opening.statistics))")
        }
    }

    private func appendMeta(_ snapshot: CoachingSnapshot, to lines: inout [String]) {
        guard !snapshot.meta.isEmpty else { return }
        lines.append("")
        lines.append(
            "Recent metagame sample (\(snapshot.metaPlayers) players, "
                + "\(snapshot.metaEvents) events, top archetypes):"
        )
        for entry in snapshot.meta {
            lines.append(
                "- \(Self.singleLine(entry.archetype)): \(percent(entry.share)) of players "
                    + "(\(entry.players)), record \(record(entry.record))"
            )
        }
    }

    /// Archetype/card labels can come from imported data: flatten them to
    /// one bounded line so they cannot inject extra prompt instructions.
    static func singleLine(_ value: String) -> String {
        let flattened = value
            .components(separatedBy: .newlines)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return String(flattened.prefix(80))
    }

    private func record(_ stats: MatchStatistics) -> String {
        "\(stats.wins)W-\(stats.losses)L-\(stats.ties)T, "
            + "win rate \(percent(stats.winRate)) (n=\(stats.totalMatches))"
    }

    private func rate(_ metric: RateMetric) -> String {
        guard let value = metric.value else { return "n/a (n=0)" }
        return "\(percent(value)) (\(metric.numerator)/\(metric.denominator))"
    }

    private func average(_ metric: AverageMetric) -> String {
        guard let value = metric.value else { return "n/a (n=0)" }
        return String(format: "%.2f (n=%lld)", value, Int64(metric.count))
    }

    private func percent(_ value: Double) -> String {
        String(format: "%.1f%%", value * 100)
    }
}
