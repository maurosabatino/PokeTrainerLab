import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// One tournament day: locked variant, running record, rounds entered
/// in a few taps between pairings, end-of-day summary. Works fully
/// offline — every tap persists locally and updates the match tracker.
struct LeagueDaySessionView: View {
    @Environment(\.appTheme) private var appTheme
    let viewModel: LeagueDayViewModel
    let sessionID: UUID

    @State private var isFinishPresented = false
    @State private var editingRound: LeagueDayRound?
    @State private var newTable = ""
    @State private var newOpponent = ""
    @State private var newArchetype = ""
    @State private var newOutcome: MatchOutcome?
    @State private var newWentFirst: Bool?

    private var session: LeagueDaySession? {
        viewModel.session(id: sessionID)
    }

    var body: some View {
        List {
            if let session {
                headerSection(session)
                roundsSection(session)
                if session.isActive {
                    addRoundSection(session)
                }
                summarySection(session)
                actionsSection(session)
            } else if !viewModel.isLoading {
                Section {
                    PTLStateView(PTLStateContent(
                        kind: .empty,
                        title: L10n.LeagueDay.title,
                        message: L10n.LeagueDay.noPastDays,
                        systemImage: "trophy"
                    ))
                }
            }
        }
        .navigationTitle(session?.title ?? L10n.LeagueDay.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isFinishPresented) {
            if let session {
                LeagueDayFinishView(viewModel: viewModel, session: session)
            }
        }
        .sheet(item: $editingRound) { round in
            LeagueDayRoundEditorView(viewModel: viewModel, sessionID: sessionID, round: round)
        }
    }

    private func headerSection(_ session: LeagueDaySession) -> some View {
        let summary = viewModel.summary(for: session)
        return Section {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(session.deckName) · \(session.variantName)")
                        .font(.headline)
                    Label(L10n.LeagueDay.variantLocked, systemImage: "lock")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    HStack(spacing: PTLSpacing.sm) {
                        Text(session.startedAt, format: .dateTime.day().month().year())
                        Text(verbatim: session.format.displayName)
                        if let placement = session.finalPlacement {
                            Text(verbatim: "#\(placement)")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(verbatim: summary.recordText)
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                    Text(L10n.LeagueDay.points(summary.points))
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            if viewModel.matchSyncFailed {
                Label(L10n.LeagueDay.matchSyncFailed, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.warning)
            }
        }
    }

    @ViewBuilder
    private func roundsSection(_ session: LeagueDaySession) -> some View {
        Section(L10n.LeagueDay.rounds) {
            if session.rounds.isEmpty {
                Text(L10n.LeagueDay.noRounds)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            ForEach(session.rounds) { round in
                roundRow(session: session, round: round)
            }
            .onDelete { offsets in
                let ids = offsets.map { session.rounds[$0].id }
                Task {
                    for id in ids {
                        await viewModel.deleteRound(sessionID: session.id, roundID: id)
                    }
                }
            }
        }
    }

    private func roundRow(session: LeagueDaySession, round: LeagueDayRound) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            HStack(spacing: PTLSpacing.sm) {
                Text(L10n.LeagueDay.round(round.number))
                    .font(.subheadline.weight(.semibold))
                if let tableNote = round.tableNote {
                    Text(verbatim: "\(L10n.LeagueDay.table) \(tableNote)")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                Spacer()
                if let outcome = round.outcome {
                    Text(L10n.LeagueDay.outcome(outcome))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(outcomeColor(outcome))
                } else {
                    Text(L10n.LeagueDay.pending)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            let opponentLine = [round.opponentName, round.opponentArchetype]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            if !opponentLine.isEmpty {
                Text(opponentLine)
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textPrimary)
            }
            if let notes = round.notes {
                Text(notes)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if session.isActive {
                HStack(spacing: PTLSpacing.sm) {
                    ForEach(MatchOutcome.allCases, id: \.self) { outcome in
                        Button {
                            Task {
                                await viewModel.recordOutcome(
                                    sessionID: session.id,
                                    roundID: round.id,
                                    outcome: round.outcome == outcome ? nil : outcome
                                )
                            }
                        } label: {
                            Text(L10n.LeagueDay.outcomeShort(outcome))
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .tint(round.outcome == outcome ? outcomeColor(outcome) : appTheme.palette.textSecondary)
                        .accessibilityLabel(L10n.LeagueDay.outcome(outcome))
                        .accessibilityIdentifier("leagueDay.round.outcome.\(outcome.rawValue)")
                    }
                    Button {
                        editingRound = round
                    } label: {
                        Image(systemName: "pencil")
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(L10n.LeagueDay.edit)
                }
            }
        }
        .padding(.vertical, PTLSpacing.xs)
    }

    private func outcomeColor(_ outcome: MatchOutcome) -> Color {
        switch outcome {
        case .win: appTheme.palette.successText
        case .loss: appTheme.palette.warning
        case .tie: appTheme.palette.textSecondary
        }
    }

    private func addRoundSection(_ session: LeagueDaySession) -> some View {
        Section(L10n.LeagueDay.addRound) {
            TextField(L10n.LeagueDay.table, text: $newTable)
            TextField(L10n.LeagueDay.opponent, text: $newOpponent)
            TextField(L10n.LeagueDay.opponentArchetype, text: $newArchetype)
                .autocorrectionDisabled()
            Picker(L10n.LeagueDay.result, selection: $newOutcome) {
                Text(L10n.LeagueDay.pending).tag(MatchOutcome?.none)
                ForEach(MatchOutcome.allCases, id: \.self) { outcome in
                    Text(L10n.LeagueDay.outcome(outcome)).tag(Optional(outcome))
                }
            }
            .pickerStyle(.segmented)
            Picker(L10n.LeagueDay.wentFirst, selection: $newWentFirst) {
                Text(L10n.LeagueDay.unknown).tag(Bool?.none)
                Text(L10n.LeagueDay.wentFirst).tag(Optional(true))
                Text(L10n.LeagueDay.wentSecond).tag(Optional(false))
            }
            Button {
                Task { await addRound(session: session) }
            } label: {
                Label(
                    L10n.LeagueDay.round(session.nextRoundNumber),
                    systemImage: "plus"
                )
            }
            .accessibilityIdentifier("leagueDay.round.add")
        }
    }

    private func addRound(session: LeagueDaySession) async {
        let round = await viewModel.addRound(
            sessionID: session.id,
            tableNote: newTable,
            opponentName: newOpponent,
            opponentArchetype: newArchetype,
            outcome: newOutcome,
            wentFirst: newWentFirst,
            notes: nil
        )
        if round != nil {
            newTable = ""
            newOpponent = ""
            newArchetype = ""
            newOutcome = nil
            newWentFirst = nil
        }
    }

    @ViewBuilder
    private func summarySection(_ session: LeagueDaySession) -> some View {
        let summary = viewModel.summary(for: session)
        Section(L10n.LeagueDay.summary) {
            LabeledContent(L10n.LeagueDay.record) {
                Text(verbatim: summary.recordText).monospacedDigit()
            }
            LabeledContent(L10n.LeagueDay.standingsPoints) {
                Text(summary.points, format: .number).monospacedDigit()
            }
            if !summary.archetypeRecords.isEmpty {
                ForEach(summary.archetypeRecords) { record in
                    HStack {
                        Text(record.archetype)
                        Spacer()
                        Text(verbatim: record.recordText)
                            .monospacedDigit()
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    @ViewBuilder
    private func actionsSection(_ session: LeagueDaySession) -> some View {
        Section {
            if session.isActive {
                Button {
                    isFinishPresented = true
                } label: {
                    Label(L10n.LeagueDay.finishDay, systemImage: "flag.checkered")
                }
                .accessibilityIdentifier("leagueDay.finish")
            } else {
                Button {
                    Task { await viewModel.reopenSession(sessionID: session.id) }
                } label: {
                    Label(L10n.LeagueDay.reopenDay, systemImage: "arrow.uturn.backward")
                }
            }
        }
    }
}

// MARK: - Round editor

private struct LeagueDayRoundEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: LeagueDayViewModel
    let sessionID: UUID
    @State private var draft: LeagueDayRound

    init(viewModel: LeagueDayViewModel, sessionID: UUID, round: LeagueDayRound) {
        self.viewModel = viewModel
        self.sessionID = sessionID
        _draft = State(initialValue: round)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.LeagueDay.table, text: optionalText(\.tableNote))
                    TextField(L10n.LeagueDay.opponent, text: optionalText(\.opponentName))
                    TextField(L10n.LeagueDay.opponentArchetype, text: $draft.opponentArchetype)
                        .autocorrectionDisabled()
                    Picker(L10n.LeagueDay.result, selection: $draft.outcome) {
                        Text(L10n.LeagueDay.pending).tag(MatchOutcome?.none)
                        ForEach(MatchOutcome.allCases, id: \.self) { outcome in
                            Text(L10n.LeagueDay.outcome(outcome)).tag(Optional(outcome))
                        }
                    }
                    Picker(L10n.LeagueDay.wentFirst, selection: $draft.wentFirst) {
                        Text(L10n.LeagueDay.unknown).tag(Bool?.none)
                        Text(L10n.LeagueDay.wentFirst).tag(Optional(true))
                        Text(L10n.LeagueDay.wentSecond).tag(Optional(false))
                    }
                    TextField(L10n.LeagueDay.notes, text: optionalText(\.notes), axis: .vertical)
                }
            }
            .navigationTitle(L10n.LeagueDay.round(draft.number))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.LeagueDay.save) {
                        Task {
                            await viewModel.updateRound(sessionID: sessionID, round: draft)
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    private func optionalText(
        _ keyPath: WritableKeyPath<LeagueDayRound, String?>
    ) -> Binding<String> {
        Binding(
            get: { draft[keyPath: keyPath] ?? "" },
            set: { draft[keyPath: keyPath] = $0.isEmpty ? nil : $0 }
        )
    }
}

// MARK: - Finish a day

private struct LeagueDayFinishView: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: LeagueDayViewModel
    let session: LeagueDaySession

    @State private var placementText = ""
    @State private var addToRegister = false
    @State private var season: String
    @State private var pointsText = ""
    @State private var eventType: ChampionshipEventType = .leagueCup

    init(viewModel: LeagueDayViewModel, session: LeagueDaySession) {
        self.viewModel = viewModel
        self.session = session
        _season = State(initialValue: viewModel.lastSeason)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    let summary = viewModel.summary(for: session)
                    LabeledContent(L10n.LeagueDay.record) {
                        Text(verbatim: summary.recordText).monospacedDigit()
                    }
                    LabeledContent(L10n.LeagueDay.standingsPoints) {
                        Text(summary.points, format: .number).monospacedDigit()
                    }
                    TextField(L10n.LeagueDay.placementOptional, text: $placementText)
                        .keyboardType(.numberPad)
                }
                Section {
                    Toggle(L10n.LeagueDay.addToRegister, isOn: $addToRegister)
                    if addToRegister {
                        TextField(L10n.LeagueDay.seasonPlaceholder, text: $season)
                        Picker(L10n.LeagueDay.eventType, selection: $eventType) {
                            ForEach(ChampionshipEventType.allCases, id: \.self) { type in
                                Text(L10n.LeagueDay.championshipEventType(type)).tag(type)
                            }
                        }
                        TextField(L10n.LeagueDay.pointsLabel, text: $pointsText)
                            .keyboardType(.numberPad)
                    }
                } footer: {
                    Text(L10n.LeagueDay.championshipHint)
                }
            }
            .navigationTitle(L10n.LeagueDay.finishDay)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.LeagueDay.finishDay) {
                        Task { await finish() }
                    }
                    .disabled(addToRegister && (Int(pointsText) == nil
                        || season.trimmingCharacters(in: .whitespaces).isEmpty))
                }
            }
        }
    }

    private func finish() async {
        let finished = await viewModel.finishSession(
            sessionID: session.id,
            finalPlacement: Int(placementText),
            championshipSeason: addToRegister ? season : nil,
            championshipPoints: addToRegister ? Int(pointsText) : nil,
            championshipEventType: eventType
        )
        if finished {
            dismiss()
        }
    }
}
