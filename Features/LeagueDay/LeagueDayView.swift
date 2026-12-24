import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// League day hub (v1.3): start/resume tournament mode, the manual
/// Championship Points register and the lent/borrowed return
/// checklist. Fully offline; entry point is Decks.
struct LeagueDayView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: LeagueDayViewModel
    @State private var isStartPresented = false
    @State private var isChampionshipEditorPresented = false
    @State private var editingChampionshipEntry: ChampionshipPointsEntry?
    @State private var isLoanEditorPresented = false
    @State private var editingLoan: CardLoan?

    init(workspace: LeagueDayWorkspace) {
        _viewModel = State(initialValue: LeagueDayViewModel(workspace: workspace))
    }

    init(viewModel: LeagueDayViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(appTheme.palette.warning)
                }
            }
            if viewModel.matchSyncFailed {
                Section {
                    Label(L10n.LeagueDay.matchSyncFailed, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.warning)
                }
            }
            tournamentSection
            championshipSection
            loansSection
            Section {
                Text(L10n.LeagueDay.localOnlyFooter)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
        .navigationTitle(L10n.LeagueDay.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
        .sheet(isPresented: $isStartPresented) {
            LeagueDayStartView(viewModel: viewModel)
        }
        .sheet(isPresented: $isChampionshipEditorPresented) {
            ChampionshipPointsEditorView(viewModel: viewModel, entry: nil)
        }
        .sheet(item: $editingChampionshipEntry) { entry in
            ChampionshipPointsEditorView(viewModel: viewModel, entry: entry)
        }
        .sheet(isPresented: $isLoanEditorPresented) {
            CardLoanEditorView(viewModel: viewModel, loan: nil)
        }
        .sheet(item: $editingLoan) { loan in
            CardLoanEditorView(viewModel: viewModel, loan: loan)
        }
    }

    // MARK: - Tournament mode

    @ViewBuilder
    private var tournamentSection: some View {
        Section {
            if let active = viewModel.activeSession {
                NavigationLink {
                    LeagueDaySessionView(viewModel: viewModel, sessionID: active.id)
                } label: {
                    sessionRow(active, isActive: true)
                }
                .accessibilityIdentifier("leagueDay.activeSession")
            } else {
                Button {
                    isStartPresented = true
                } label: {
                    Label(L10n.LeagueDay.startDay, systemImage: "trophy")
                }
                .disabled(viewModel.decks.isEmpty)
                .accessibilityIdentifier("leagueDay.start")
                if viewModel.decks.isEmpty, !viewModel.isLoading {
                    Text(L10n.LeagueDay.noDecks)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            ForEach(viewModel.pastSessions) { session in
                NavigationLink {
                    LeagueDaySessionView(viewModel: viewModel, sessionID: session.id)
                } label: {
                    sessionRow(session, isActive: false)
                }
            }
            .onDelete { offsets in
                let ids = offsets.map { viewModel.pastSessions[$0].id }
                Task { for id in ids { await viewModel.deleteSession(id: id) } }
            }
        } header: {
            Text(L10n.LeagueDay.activeDay)
        } footer: {
            Text(L10n.LeagueDay.startHint)
        }
    }

    private func sessionRow(_ session: LeagueDaySession, isActive: Bool) -> some View {
        let summary = viewModel.summary(for: session)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: PTLSpacing.sm) {
                Text(session.title).font(.headline)
                if isActive {
                    PTLBadge(L10n.LeagueDay.activeDay)
                }
                Spacer()
                Text(verbatim: summary.recordText)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            Text(verbatim: "\(session.deckName) · \(session.variantName)")
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            HStack(spacing: PTLSpacing.sm) {
                Text(session.startedAt, format: .dateTime.day().month().year())
                Text(L10n.LeagueDay.points(summary.points))
                if let placement = session.finalPlacement {
                    Text(verbatim: "#\(placement)")
                }
            }
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    // MARK: - Championship Points

    @ViewBuilder
    private var championshipSection: some View {
        Section {
            ForEach(viewModel.seasonTotals) { total in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: total.season).font(.headline)
                        Text(L10n.LeagueDay.seasonSummary(
                            points: total.totalPoints, events: total.eventCount
                        ))
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    Spacer()
                    Text(L10n.LeagueDay.points(total.totalPoints))
                        .font(.headline)
                        .monospacedDigit()
                }
            }
            ForEach(viewModel.championshipPoints) { entry in
                Button {
                    editingChampionshipEntry = entry
                } label: {
                    championshipRow(entry)
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in
                let ids = offsets.map { viewModel.championshipPoints[$0].id }
                Task { for id in ids { await viewModel.deleteChampionshipPoints(id: id) } }
            }
            Button {
                isChampionshipEditorPresented = true
            } label: {
                Label(L10n.LeagueDay.addChampionshipPoints, systemImage: "plus")
            }
            .accessibilityIdentifier("leagueDay.cp.add")
        } header: {
            Text(L10n.LeagueDay.championshipPoints)
        } footer: {
            Text(L10n.LeagueDay.championshipHint)
        }
    }

    private func championshipRow(_ entry: ChampionshipPointsEntry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.eventName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(appTheme.palette.textPrimary)
                HStack(spacing: PTLSpacing.sm) {
                    Text(entry.date, format: .dateTime.day().month().year())
                    Text(L10n.LeagueDay.championshipEventType(entry.eventType))
                    Text(verbatim: entry.season)
                    if let placement = entry.placement {
                        Text(verbatim: "#\(placement)")
                    }
                }
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            }
            Spacer()
            Text(L10n.LeagueDay.points(entry.points))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(appTheme.palette.textPrimary)
        }
        .contentShape(Rectangle())
    }

    // MARK: - Loans

    @ViewBuilder
    private var loansSection: some View {
        Section {
            if viewModel.outstandingLoans.isEmpty, viewModel.returnedLoans.isEmpty {
                Text(L10n.LeagueDay.noLoans)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            ForEach(viewModel.outstandingLoans) { loan in
                loanRow(loan)
            }
            .onDelete { offsets in
                let ids = offsets.map { viewModel.outstandingLoans[$0].id }
                Task { for id in ids { await viewModel.deleteLoan(id: id) } }
            }
            ForEach(viewModel.returnedLoans) { loan in
                loanRow(loan)
            }
            .onDelete { offsets in
                let ids = offsets.map { viewModel.returnedLoans[$0].id }
                Task { for id in ids { await viewModel.deleteLoan(id: id) } }
            }
            Button {
                isLoanEditorPresented = true
            } label: {
                Label(L10n.LeagueDay.addLoan, systemImage: "plus")
            }
            .accessibilityIdentifier("leagueDay.loan.add")
        } header: {
            Text(L10n.LeagueDay.returnChecklist)
        } footer: {
            Text(L10n.LeagueDay.loansHint)
        }
    }

    private func loanRow(_ loan: CardLoan) -> some View {
        let overdue = loan.isOverdue(now: Date())
        return HStack(spacing: PTLSpacing.md) {
            Button {
                Task { await viewModel.toggleLoanReturned(loan) }
            } label: {
                Image(systemName: loan.isFullyReturned ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(loan.isFullyReturned ? appTheme.palette.successText : appTheme.palette.textSecondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                loan.isFullyReturned
                    ? L10n.LeagueDay.markOutstanding
                    : L10n.LeagueDay.markReturned
            )
            Button {
                editingLoan = loan
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: PTLSpacing.sm) {
                        Text(loan.cardName)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(appTheme.palette.textPrimary)
                        PTLBadge(L10n.LeagueDay.loanDirection(loan.direction))
                        if overdue {
                            PTLBadge(L10n.LeagueDay.overdue)
                        }
                    }
                    HStack(spacing: PTLSpacing.sm) {
                        Text(L10n.LeagueDay.outstandingCopies(
                            loan.outstandingQuantity, of: loan.quantity
                        ))
                        Text(loan.counterparty)
                        if let expectedReturnAt = loan.expectedReturnAt, !loan.isFullyReturned {
                            Text(expectedReturnAt, format: .dateTime.day().month().year())
                        }
                        if loan.isFullyReturned {
                            Text(L10n.LeagueDay.returned)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(overdue ? appTheme.palette.warning : appTheme.palette.textSecondary)
                    if let purpose = loan.purpose {
                        Text(purpose)
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        LeagueDayView(viewModel: LeagueDayViewModel(
            repository: PreviewLeagueDayRepository(),
            deckRepository: PreviewLeagueDayDeckRepository(),
            personalEventRepository: PreviewLeagueDayEventRepository()
        ))
    }
}

private struct PreviewLeagueDayRepository: LeagueDayRepository {
    func store() async throws -> LeagueDayStore {
        LeagueDayStore(
            championshipPoints: [ChampionshipPointsEntry(
                season: "2025-26", eventType: .leagueCup,
                eventName: "League Cup", placement: 4, points: 50
            )],
            loans: [CardLoan(
                direction: .lentOut, variantID: "p1", deckLimitID: "deck_pikachu",
                cardName: "Pikachu", quantity: 2, counterparty: "Luca"
            )]
        )
    }

    func saveSession(_ session: LeagueDaySession) async throws {}
    func deleteSession(id: LeagueDaySession.ID) async throws {}
    func saveChampionshipPoints(_ entry: ChampionshipPointsEntry) async throws {}
    func deleteChampionshipPoints(id: ChampionshipPointsEntry.ID) async throws {}
    func saveLoan(_ loan: CardLoan) async throws {}
    func deleteLoan(id: CardLoan.ID) async throws {}
}

private struct PreviewLeagueDayDeckRepository: DeckRepository {
    func decks() async throws -> [Deck] { [Deck(name: "Charizard")] }
    func deck(id: Deck.ID) async throws -> Deck? { nil }
    func save(_ deck: Deck) async throws {}
    func delete(id: Deck.ID) async throws {}
}

private struct PreviewLeagueDayEventRepository: PersonalEventRepository {
    func events() async throws -> [PersonalEvent] { [] }
    func save(_ event: PersonalEvent) async throws {}
    func delete(id: PersonalEvent.ID) async throws {}
}
#endif
