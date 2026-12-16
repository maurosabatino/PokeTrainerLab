import PokeTrainerLabDomain
import SwiftUI

struct BattleLogView: View {
    private let parsed: ParsedMatchLog
    private let text: String

    init(text: String) {
        self.text = text
        self.parsed = ParseMatchLogUseCase().execute(text)
    }

    var body: some View {
        List {
            if parsed.turns.isEmpty {
                Section {
                    Text(L10n.Decks.Competition.unrecognizedBattleLog)
                        .foregroundStyle(PTLColors.secondaryText)
                    Text(verbatim: text).textSelection(.enabled)
                }
            } else {
                Section {
                    LabeledContent(L10n.Decks.Competition.recordedTurns) {
                        Text(parsed.turns.count, format: .number)
                    }
                    if let first = parsed.turns.first(where: { $0.prizesTaken > 0 }) {
                        LabeledContent(L10n.Decks.Competition.firstPrize) {
                            Text(first.number, format: .number)
                        }
                    }
                }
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

    private func actions(_ lines: [String]) -> some View {
        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
            Text(verbatim: line).textSelection(.enabled)
        }
    }
}
