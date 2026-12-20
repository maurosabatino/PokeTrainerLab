import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct TournamentBrowserView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var model: TournamentBrowserViewModel
    @State private var search = ""
    private let repository: TournamentRepository
    private let logger: AppLogger?

    init(repository: TournamentRepository, logger: AppLogger? = nil) {
        self.repository = repository
        self.logger = logger
        _model = State(initialValue: TournamentBrowserViewModel(repository: repository, logger: logger))
    }

    private var visibleEvents: [Tournament] {
        search.isEmpty ? model.events : model.events.filter { $0.name.localizedStandardContains(search) }
    }

    var body: some View {
        List {
            Section {
                TournamentFormatPicker(selection: model.format) { format in
                    Task { await model.selectFormat(format) }
                }
            }
            Section {
                NavigationLink {
                    MetagameView(repository: repository, format: model.format, logger: logger)
                } label: {
                    Label(L10n.Tournaments.meta, systemImage: "chart.bar")
                }
                .accessibilityIdentifier("metagame.open")
                if let url = URL(string: "https://limitlesstcg.com/tournaments") {
                    Link(destination: url) {
                        Label(L10n.Tournaments.paper, systemImage: "arrow.up.right")
                    }
                }
                if let url = URL(string: "https://www.rk9.gg/") {
                    Link(destination: url) {
                        Label(L10n.Tournaments.rk9, systemImage: "arrow.up.right")
                    }
                }
            } footer: {
                Text(L10n.Tournaments.rk9Info)
            }

            Section(L10n.Tournaments.source) {
                ForEach(visibleEvents) { event in
                    NavigationLink {
                        TournamentResultsView(event: event, repository: repository, logger: logger)
                    } label: {
                        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                            Text(event.name).font(.headline)
                            HStack {
                                Text(event.date, format: .dateTime.day().month().year())
                                Spacer()
                                Text(L10n.Tournaments.players(event.players))
                            }
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                        }
                    }
                    .accessibilityIdentifier("tournament.event.\(event.id)")
                }
                if let error = model.errorMessage {
                    PTLStateView(
                        PTLStateContent(kind: .error, title: L10n.Common.errorTitle, message: error)
                    )
                } else if visibleEvents.isEmpty && !model.isLoading {
                    PTLStateView(
                        PTLStateContent(kind: .empty, title: L10n.Tournaments.noEvents, systemImage: "trophy")
                    )
                }
                if model.isLoading {
                    PTLStateView(PTLStateContent(kind: .loading, title: L10n.Common.loading))
                } else if model.hasMore {
                    Button(model.errorMessage == nil ? L10n.Tournaments.loadMore : L10n.Decks.Notes.retry) {
                        Task { await model.loadNextPage() }
                    }
                }
            }
        }
        .navigationTitle(L10n.Tournaments.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search)
        .task {
            if model.events.isEmpty { await model.loadNextPage() }
        }
    }
}

struct TournamentFormatPicker: View {
    let selection: TournamentFormat
    let onSelect: (TournamentFormat) -> Void

    var body: some View {
        Picker(L10n.Tournaments.format, selection: Binding(get: { selection }, set: onSelect)) {
            ForEach(TournamentFormat.allCases, id: \.self) { format in
                Text(L10n.Tournaments.formatName(format)).tag(format)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("tournaments.format")
    }
}

#Preview {
    NavigationStack {
        TournamentBrowserView(repository: PreviewTournamentRepository())
    }
}

private struct PreviewTournamentRepository: TournamentRepository {
    func tournaments(format: TournamentFormat, page: Int) async throws -> TournamentPage {
        let event = Tournament(id: "preview", name: "League Cup", date: .now, players: 64, format: format)
        return TournamentPage(events: [event], hasMore: false)
    }

    func standings(tournamentID: Tournament.ID) async throws -> [TournamentStanding] {
        [TournamentStanding(
            id: "preview-player", playerName: "Alex", placing: 1, archetypeID: "dragapult",
            archetypeName: "Dragapult", record: MatchStatistics(wins: 6, losses: 1, ties: 1)
        )]
    }
}
