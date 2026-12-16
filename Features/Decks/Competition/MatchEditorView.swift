import PokeTrainerLabDomain
import SwiftUI

struct MatchEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var opponent: String
    @State private var outcome: MatchOutcome
    @State private var event: String
    @State private var format: DeckFormat
    @State private var date: Date
    @State private var notes: String
    @State private var battleLog: String
    @State private var didFail = false
    private let record: MatchRecord
    private let model: DeckCompetitionViewModel

    init(record: MatchRecord, model: DeckCompetitionViewModel) {
        self.record = record
        self.model = model
        _opponent = State(initialValue: record.opponentArchetype.name)
        _outcome = State(initialValue: record.outcome)
        _event = State(initialValue: record.event ?? "")
        _format = State(initialValue: record.format)
        _date = State(initialValue: record.playedAt)
        _notes = State(initialValue: record.notes ?? "")
        _battleLog = State(initialValue: record.battleLog ?? "")
    }

    private var opponentName: String { opponent.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.Decks.Competition.opponent, text: $opponent)
                        .accessibilityIdentifier("match.opponent")
                    Picker(L10n.Decks.Competition.outcomeTitle, selection: $outcome) {
                        ForEach(MatchOutcome.allCases, id: \.self) { value in
                            Text(L10n.Decks.Competition.outcome(value)).tag(value)
                        }
                    }
                    TextField(L10n.Decks.Competition.event, text: $event)
                        .accessibilityIdentifier("match.event")
                    Picker(L10n.Decks.Competition.format, selection: $format) {
                        ForEach(DeckFormat.allCases, id: \.self) { value in
                            Text(value.displayName).tag(value)
                        }
                    }
                    DatePicker(L10n.Decks.Competition.date, selection: $date, displayedComponents: .date)
                }
                CompetitionNotesField(notes: $notes)
                Section(L10n.Decks.Competition.battleLog) {
                    PasteButton(payloadType: String.self) { values in
                        if let value = values.first { battleLog = value }
                    }
                    if !battleLog.isEmpty {
                        NavigationLink(L10n.Decks.Competition.reviewBattleLog) { BattleLogView(text: battleLog) }
                            .accessibilityIdentifier("battleLog.open")
                        Button(role: .destructive) { battleLog = "" } label: {
                            Text(L10n.Decks.Competition.removeBattleLog)
                        }
                    }
                }
                if didFail, let message = model.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle")
                }
            }
            .disabled(model.isWorking)
            .navigationTitle(L10n.Decks.Competition.matchTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Decks.Create.cancel) { dismiss() }
                        .disabled(model.isWorking)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Decks.Notes.save) { Task { await save() } }
                        .disabled(opponentName.isEmpty || model.isWorking)
                        .accessibilityIdentifier("competition.save")
                }
            }
        }
        .interactiveDismissDisabled(model.isWorking)
    }

    private func save() async {
        let saved = await model.save(MatchRecord(
            id: record.id, deckID: record.deckID, opponentArchetype: DeckArchetype(name: opponentName),
            outcome: outcome, event: event.trimmedCompetitionField, format: format, playedAt: date,
            notes: notes.trimmedCompetitionField, battleLog: battleLog.trimmedCompetitionField
        ))
        if saved { dismiss() } else { didFail = true }
    }
}

struct CompetitionNotesField: View {
    @Binding var notes: String

    var body: some View {
        Section(L10n.Decks.Notes.body) {
            TextEditor(text: $notes)
                .frame(minHeight: 100)
                .accessibilityLabel(L10n.Decks.Notes.body)
        }
    }
}

extension String {
    fileprivate var trimmedCompetitionField: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

struct MatchupEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var opponent: String
    @State private var assessment: MatchupAssessment
    @State private var notes: String
    @State private var didFail = false
    private let entry: MatchupEntry
    private let model: DeckCompetitionViewModel

    init(entry: MatchupEntry, model: DeckCompetitionViewModel) {
        self.entry = entry
        self.model = model
        _opponent = State(initialValue: entry.opponentArchetype.name)
        _assessment = State(initialValue: entry.assessment)
        _notes = State(initialValue: entry.notes ?? "")
    }

    private var opponentName: String { opponent.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.Decks.Competition.opponent, text: $opponent)
                        .accessibilityIdentifier("matchup.opponent")
                    Picker(L10n.Decks.Competition.assessmentTitle, selection: $assessment) {
                        ForEach(MatchupAssessment.allCases, id: \.self) { value in
                            Text(L10n.Decks.Competition.assessment(value)).tag(value)
                        }
                    }
                }
                CompetitionNotesField(notes: $notes)
                if didFail, let message = model.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle")
                }
            }
            .disabled(model.isWorking)
            .navigationTitle(L10n.Decks.Competition.matrix)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Decks.Create.cancel) { dismiss() }
                        .disabled(model.isWorking)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Decks.Notes.save) { Task { await save() } }
                        .disabled(opponentName.isEmpty || model.isWorking)
                        .accessibilityIdentifier("competition.save")
                }
            }
        }
        .interactiveDismissDisabled(model.isWorking)
    }

    private func save() async {
        let saved = await model.save(MatchupEntry(
            id: entry.id, deckID: entry.deckID, opponentArchetype: DeckArchetype(name: opponentName),
            assessment: assessment, notes: notes.trimmedCompetitionField
        ))
        if saved { dismiss() } else { didFail = true }
    }
}
