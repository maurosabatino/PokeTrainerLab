import Foundation

public enum GameReviewPromptError: Error, Sendable, Equatable {
    /// The stored text has no recognizable turns, so player names cannot
    /// be identified and redacted. Nothing is built and nothing is sent:
    /// an unredacted raw log never leaves the device through this path.
    case unrecognizedLog
}

/// The model's answer split by the mandated section markers. Anything
/// the model wrote outside the markers lands in `inferences`, never in
/// `facts`: only the log states facts.
public struct GameReviewSections: Sendable, Equatable {
    public let facts: String
    public let inferences: String
    public let testNext: String

    public init(facts: String, inferences: String, testNext: String) {
        self.facts = facts
        self.inferences = inferences
        self.testNext = testNext
    }
}

/// Builds the exact, minimized payload for a per-match AI review (v1.2),
/// reusing the BYOK coaching provider and its consent contract: the UI
/// previews `CoachingPrompt.previewText` verbatim and sends only after
/// explicit consent for that single request.
///
/// Minimization, compared with the stored match:
/// - player names are replaced with "You" / "Opponent" (or "Player A/B"
///   when the log does not identify the copying player);
/// - no deck/variant name, event, date, notes, or opponent identity;
/// - the opening hand is not repeated as its own fact line;
/// - turn actions are capped, with the truncation declared in-payload.
/// Extracted log facts and the turn transcript are separate payload
/// sections, and the system prompt forces the answer into FACTS /
/// INFERENCES / TEST NEXT so inference is never dressed as log fact.
public struct BuildGameReviewPromptUseCase: Sendable {
    /// Hard cap on the transcript inside the payload. A real TCG Live
    /// export fits well below this; the cap bounds cost and exposure.
    public static let maxTranscriptCharacters = 12_000

    public init() {}

    public func execute(
        match: MatchRecord, languageCode: String
    ) throws -> CoachingPrompt {
        guard let battleLog = match.battleLog, !battleLog.isEmpty else {
            throw GameReviewPromptError.unrecognizedLog
        }
        let parsed = ParseMatchLogUseCase().execute(ParseMatchLogUseCase.capped(battleLog))
        guard !parsed.turns.isEmpty, parsed.analysis.players.count >= 2 else {
            throw GameReviewPromptError.unrecognizedLog
        }
        let labels = Self.playerLabels(analysis: parsed.analysis)
        return CoachingPrompt(
            systemPrompt: Self.systemPrompt(languageCode: languageCode),
            userPrompt: Self.userPrompt(match: match, parsed: parsed, labels: labels)
        )
    }

    /// Splits a model answer on the mandated markers. Marker lines are
    /// matched case-insensitively at line start; unmarked text is treated
    /// as inference (see `GameReviewSections`).
    public static func parseSections(_ text: String) -> GameReviewSections {
        var buckets: [String: [String]] = ["facts": [], "inferences": [], "testNext": []]
        var current = "inferences"
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let upper = trimmed.uppercased()
            if upper.hasPrefix("FACTS:") || upper == "FACTS" {
                current = "facts"
                let rest = String(trimmed.dropFirst("FACTS:".count))
                    .trimmingCharacters(in: .whitespaces)
                if !rest.isEmpty { buckets[current, default: []].append(rest) }
            } else if upper.hasPrefix("INFERENCES:") || upper == "INFERENCES" {
                current = "inferences"
                let rest = String(trimmed.dropFirst("INFERENCES:".count))
                    .trimmingCharacters(in: .whitespaces)
                if !rest.isEmpty { buckets[current, default: []].append(rest) }
            } else if upper.hasPrefix("TEST NEXT:") || upper == "TEST NEXT" {
                current = "testNext"
                let rest = String(trimmed.dropFirst("TEST NEXT:".count))
                    .trimmingCharacters(in: .whitespaces)
                if !rest.isEmpty { buckets[current, default: []].append(rest) }
            } else {
                buckets[current, default: []].append(line)
            }
        }
        func joined(_ key: String) -> String {
            (buckets[key] ?? []).joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return GameReviewSections(
            facts: joined("facts"), inferences: joined("inferences"),
            testNext: joined("testNext")
        )
    }

    // MARK: - Payload

    private static func playerLabels(analysis: BattleLogAnalysis) -> [String: String] {
        var labels: [String: String] = [:]
        if let user = analysis.userPlayer {
            labels[user] = "You"
            for player in analysis.players where player.player != user {
                labels[player.player] = "Opponent"
            }
        } else {
            for (index, player) in analysis.players.enumerated() {
                labels[player.player] = index == 0 ? "Player A" : "Player B"
            }
        }
        return labels
    }

    private static func systemPrompt(languageCode: String) -> String {
        let safeLanguage = languageCode.range(
            of: "^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$", options: .regularExpression
        ) != nil ? languageCode : "en"
        return """
        You are a Pokémon TCG competitive coach reviewing one recorded game. \
        Answer in the language with BCP-47 code "\(safeLanguage)".
        The payload separates LOG FACTS (extracted from the battle log) from \
        the TURN TRANSCRIPT. Never invent cards, draws, prizes, or rules. \
        Anything not stated in the payload is unknown: say so instead of \
        guessing, and remember the log does not show either player's hand \
        except where a line states it.
        Structure the answer with exactly these three section markers, each \
        on its own line, in this order:
        FACTS:
        Only what the log states: result, setup, prize race, turning points \
        that are directly visible in the transcript. No advice here.
        INFERENCES:
        Your interpretation, explicitly labelled as inference: sequencing \
        alternatives, resource decisions, and what might have changed the \
        outcome. Mark uncertain reads as uncertain.
        TEST NEXT:
        Two or three concrete things to test in the next games of this \
        matchup, each with what to observe to confirm or refute it.
        Be concise and concrete; do not repeat the whole transcript back.
        """
    }

    private static func userPrompt(
        match: MatchRecord, parsed: ParsedMatchLog, labels: [String: String]
    ) -> String {
        var lines: [String] = []
        lines.append("Format: \(match.format.displayName)")
        lines.append(
            "Opponent archetype (player-declared): "
                + BuildCoachingPromptUseCase.singleLine(match.opponentArchetype.name)
        )
        lines.append("Recorded result for You: \(match.outcome.rawValue)")
        if let wentFirst = match.wentFirst {
            lines.append("You went \(wentFirst ? "first" : "second") (player-declared).")
        }
        lines.append("")
        lines.append("LOG FACTS (extracted from the battle log, nothing inferred):")
        lines.append(contentsOf: factLines(parsed: parsed, labels: labels))
        lines.append("")
        lines.append("TURN TRANSCRIPT (player names replaced, actions as logged):")
        let transcript = transcriptLines(parsed: parsed, labels: labels)
        lines.append(contentsOf: transcript.lines)
        if transcript.truncated {
            lines.append("[Transcript truncated at \(maxTranscriptCharacters) characters.]")
        }
        if parsed.analysis.unrecognizedLineCount > 0 {
            lines.append(
                "[\(parsed.analysis.unrecognizedLineCount) log lines matched no known "
                    + "pattern; they are included verbatim above.]"
            )
        }
        if parsed.analysis.isTruncated {
            lines.append("[The stored log appears truncated: setup or result section missing.]")
        }
        return lines.joined(separator: "\n")
    }

    private static func factLines(
        parsed: ParsedMatchLog, labels: [String: String]
    ) -> [String] {
        var lines: [String] = ["- Turns recorded: \(parsed.turns.count)"]
        for summary in parsed.analysis.players {
            let label = labels[summary.player] ?? "Player"
            var parts = ["Prizes taken: \(summary.prizesTaken)"]
            if let firstPrizeTurn = summary.firstPrizeTurn {
                parts.append("first Prize on own turn \(firstPrizeTurn)")
            }
            parts.append("mulligans: \(summary.setup.mulligans)")
            if let active = summary.setup.activePokemon {
                parts.append("setup Active: \(BuildCoachingPromptUseCase.singleLine(active))")
            }
            if !summary.setup.benchPokemon.isEmpty {
                let bench = summary.setup.benchPokemon
                    .map { BuildCoachingPromptUseCase.singleLine($0) }
                    .joined(separator: ", ")
                parts.append("setup Bench: \(bench)")
            }
            if let wentFirst = summary.wentFirst {
                parts.append("went \(wentFirst ? "first" : "second")")
            }
            lines.append("- \(label): \(parts.joined(separator: "; "))")
        }
        return lines
    }

    private static func transcriptLines(
        parsed: ParsedMatchLog, labels: [String: String]
    ) -> (lines: [String], truncated: Bool) {
        var lines: [String] = []
        var characters = 0
        for turn in parsed.turns {
            let header = "Turn \(turn.number) — \(labels[turn.player] ?? "Player")"
            for line in [header] + turn.actions.map({ redact($0, labels: labels) }) {
                characters += line.count + 1
                if characters > maxTranscriptCharacters {
                    return (lines, true)
                }
                lines.append(line)
            }
        }
        return (lines, false)
    }

    /// Replaces every occurrence of a player name (including possessive
    /// "Name's") with its label. Longest names first so a name that is a
    /// prefix of the other cannot partially redact it.
    private static func redact(_ line: String, labels: [String: String]) -> String {
        var result = line
        for (name, label) in labels.sorted(by: { $0.key.count > $1.key.count }) where !name.isEmpty {
            result = result.replacingOccurrences(of: "\(name)'s", with: "\(label)'s")
            result = result.replacingOccurrences(of: name, with: label)
        }
        return result
    }
}
