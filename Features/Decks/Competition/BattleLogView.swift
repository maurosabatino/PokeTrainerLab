import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct BattleLogView: View {
    @Environment(\.appTheme) private var appTheme
    private let parsed: ParsedMatchLog
    private let text: String

    init(text: String) {
        // Cap before parsing/rendering: the unrecognized branch below
        // shows the text verbatim, so an unbounded log would also be
        // an unbounded Text.
        let capped = ParseMatchLogUseCase.capped(text)
        self.text = capped
        self.parsed = ParseMatchLogUseCase().execute(capped)
    }

    var body: some View {
        List {
            if parsed.turns.isEmpty {
                Section {
                    Text(L10n.Decks.Competition.unrecognizedBattleLog)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    Text(verbatim: text).textSelection(.enabled)
                }
            } else {
                analysisSection
                if !parsed.setup.isEmpty {
                    Section(L10n.Decks.Competition.battleSetup) {
                        actions(parsed.setup)
                    }
                }
                ForEach(Array(parsed.turns.enumerated()), id: \.offset) { _, turn in
                    Section {
                        actions(turn.actions)
                    } header: {
                        Text(L10n.Decks.Competition.battleTurn(turn.number, player: turn.player))
                    }
                }
            }
        }
        .navigationTitle(L10n.Decks.Competition.battleLog)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var analysisSection: some View {
        let analysis = parsed.analysis
        Section {
            LabeledContent(L10n.Decks.Competition.recordedTurns) {
                Text(parsed.turns.count, format: .number)
            }
            if let first = parsed.turns.first(where: { $0.prizesTaken > 0 }) {
                LabeledContent(L10n.Decks.Competition.firstPrize) {
                    Text(first.number, format: .number)
                }
            }
            if analysis.isTruncated {
                Label(L10n.Decks.Competition.previewTruncated, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if analysis.unrecognizedLineCount > 0 {
                Text(L10n.Decks.Competition.previewUnrecognized(analysis.unrecognizedLineCount))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
        ForEach(analysis.players, id: \.player) { summary in
            Section {
                if let active = summary.setup.activePokemon {
                    LabeledContent(L10n.Decks.Competition.setupActive) { Text(verbatim: active) }
                }
                if !summary.setup.benchPokemon.isEmpty {
                    LabeledContent(L10n.Decks.Competition.setupBench) {
                        Text(verbatim: summary.setup.benchPokemon.joined(separator: ", "))
                    }
                }
                LabeledContent(L10n.Decks.Competition.setupMulligans) {
                    Text(summary.setup.mulligans, format: .number)
                }
                if let wentFirst = summary.wentFirst {
                    LabeledContent(L10n.Decks.Competition.wentFirstTitle) {
                        Text(wentFirst
                            ? L10n.Decks.Competition.goingFirst
                            : L10n.Decks.Competition.goingSecond)
                    }
                }
                LabeledContent(L10n.Decks.Competition.previewPrizesTaken) {
                    Text(summary.prizesTaken, format: .number)
                }
            } header: {
                Text(verbatim: summary.player)
            }
        }
    }

    private func actions(_ lines: [String]) -> some View {
        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
            Text(verbatim: line).textSelection(.enabled)
        }
    }
}

/// Confirmation preview shown in the match editor before a pasted battle
/// log is saved. Extracted facts are proposals: applying them is an
/// explicit tap, every field stays editable, and a duplicate log blocks
/// saving until the player opts to save anyway.
struct BattleLogPreviewSection: View {
    @Environment(\.appTheme) private var appTheme
    let analysis: BattleLogAnalysis
    let proposedVariantName: String?
    let isDuplicate: Bool
    @Binding var saveAnyway: Bool
    let onApply: () -> Void

    var body: some View {
        Section {
            if let user = analysis.userSummary, let opponent = analysis.opponentSummary {
                Text(L10n.Decks.Competition.previewPlayers(user.player, opponent.player))
                if let wentFirst = user.wentFirst {
                    LabeledContent(L10n.Decks.Competition.wentFirstTitle) {
                        Text(wentFirst
                            ? L10n.Decks.Competition.goingFirst
                            : L10n.Decks.Competition.goingSecond)
                    }
                }
                if let outcome = analysis.outcomeForUser {
                    LabeledContent(L10n.Decks.Competition.outcomeTitle) {
                        Text(L10n.Decks.Competition.outcome(outcome))
                    }
                }
                LabeledContent(L10n.Decks.Competition.previewPrizes) {
                    Text(verbatim: "\(user.prizesTaken)–\(opponent.prizesTaken)")
                }
                if let active = user.setup.activePokemon {
                    LabeledContent(L10n.Decks.Competition.setupActive) { Text(verbatim: active) }
                }
                LabeledContent(L10n.Decks.Competition.setupMulligans) {
                    Text(user.setup.mulligans, format: .number)
                }
            } else {
                Text(L10n.Decks.Competition.previewUnknownPlayer)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if let proposedVariantName {
                Text(L10n.Decks.Competition.previewVariantProposal(proposedVariantName))
            }
            if analysis.isTruncated {
                Label(L10n.Decks.Competition.previewTruncated, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if analysis.unrecognizedLineCount > 0 {
                Text(L10n.Decks.Competition.previewUnrecognized(analysis.unrecognizedLineCount))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if isDuplicate {
                Label(L10n.Decks.Competition.previewDuplicate, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(appTheme.palette.textSecondary)
                Toggle(L10n.Decks.Competition.previewSaveAnyway, isOn: $saveAnyway)
                    .accessibilityIdentifier("battleLog.saveAnyway")
            }
            Button(L10n.Decks.Competition.previewApply) { onApply() }
                .accessibilityIdentifier("battleLog.applyProposals")
        } header: {
            Text(L10n.Decks.Competition.previewTitle)
        } footer: {
            Text(L10n.Decks.Competition.previewExplanation)
        }
    }
}
