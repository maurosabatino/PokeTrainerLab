import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct TournamentResultsView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.tournamentWorkspace) private var workspace
    @State private var model: TournamentResultsViewModel
    @State private var selectedStanding: TournamentStanding?
    @State private var showAll = false
    private let event: Tournament

    init(event: Tournament, repository: TournamentRepository, logger: AppLogger?) {
        self.event = event
        _model = State(initialValue: TournamentResultsViewModel(repository: repository, logger: logger))
    }

    var body: some View {
        List {
            Section {
                Text(event.name).font(.headline)
                LabeledContent(L10n.Decks.Competition.date) {
                    Text(event.date, format: .dateTime.day().month().year())
                }
                LabeledContent(L10n.Decks.Competition.format, value: DeckFormat.standard.displayName)
                if let url = URL(string: "https://play.limitlesstcg.com/tournament")?.appendingPathComponent(event.id) {
                    Link(L10n.Tournaments.openSource, destination: url)
                }
            }
            Section(showAll ? L10n.Tournaments.standings : L10n.Tournaments.topEight) {
                if model.isLoading {
                    PTLStateView(PTLStateContent(kind: .loading, title: L10n.Common.loading))
                }
                if let error = model.errorMessage {
                    PTLStateView(
                        PTLStateContent(
                            kind: .error,
                            title: L10n.Common.errorTitle,
                            message: error,
                            actionTitle: L10n.Common.retry
                        )
                    ) {
                        Task { await model.load(event: event) }
                    }
                } else if model.loaded && model.standings.isEmpty {
                    PTLStateView(
                        PTLStateContent(kind: .empty, title: L10n.Tournaments.noStandings, systemImage: "trophy")
                    )
                }
                ForEach(model.standings.prefix(showAll ? model.standings.count : 8)) { standing in
                    if !standing.decklist.isEmpty, workspace != nil {
                        Button { selectedStanding = standing } label: {
                            standingRow(standing, canImport: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("tournament.decklist.\(standing.placing ?? 0)")
                    } else {
                        standingRow(standing, canImport: false)
                    }
                }
                if !showAll && model.standings.count > 8 {
                    Button(L10n.Tournaments.showAll) { showAll = true }
                }
            }
        }
        .navigationTitle(event.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if !model.loaded { await model.load(event: event) }
        }
        .sheet(item: $selectedStanding) { standing in
            if let workspace {
                DeckImportView(
                    cardRepository: workspace.cardRepository,
                    deckRepository: workspace.deckRepository,
                    userProfileRepository: workspace.userProfileRepository,
                    logger: workspace.logger,
                    tournamentDecklist: standing.decklist,
                    initialDeckName: standing.archetypeName ?? standing.playerName,
                    onDeckImported: workspace.onDeckImported
                )
            }
        }
    }

    private func standingRow(_ standing: TournamentStanding, canImport: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.sm) {
            Text(standing.placing ?? 0, format: .number)
                .monospacedDigit()
                .frame(minWidth: 24, alignment: .leading)
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(standing.playerName).font(.headline)
                if let archetype = standing.archetypeName {
                    Text(archetype).foregroundStyle(appTheme.palette.textSecondary)
                }
                if canImport {
                    Text(L10n.Tournaments.previewDecklist).font(.caption).foregroundStyle(appTheme.palette.accent)
                } else {
                    Text(L10n.Tournaments.noDecklist).font(.caption).foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            Spacer(minLength: 0)
            if let record = standing.record {
                Text(L10n.Decks.Competition.record(record))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }
}
