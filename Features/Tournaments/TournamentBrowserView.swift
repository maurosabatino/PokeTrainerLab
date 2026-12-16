import PokeTrainerLabDomain
import SwiftUI

struct TournamentBrowserView: View {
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
                NavigationLink {
                    MetagameView(repository: repository, logger: logger)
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
                            .foregroundStyle(PTLColors.secondaryText)
                        }
                    }
                    .accessibilityIdentifier("tournament.event.\(event.id)")
                }
                if let error = model.errorMessage {
                    Text(error).foregroundStyle(PTLColors.secondaryText)
                } else if visibleEvents.isEmpty && !model.isLoading {
                    Text(L10n.Tournaments.noEvents).foregroundStyle(PTLColors.secondaryText)
                }
                if model.isLoading {
                    ProgressView()
                } else if model.hasMore {
                    Button(model.errorMessage == nil ? L10n.Tournaments.loadMore : L10n.Decks.Notes.retry) {
                        Task { await model.loadNextPage() }
                    }
                }
            }
        }
        .navigationTitle(L10n.Tournaments.title)
        .searchable(text: $search)
        .task {
            if model.events.isEmpty { await model.loadNextPage() }
        }
    }
}

#Preview {
    NavigationStack {
        TournamentBrowserView(repository: PreviewTournamentRepository())
    }
}

private struct PreviewTournamentRepository: TournamentRepository {
    func tournaments(page: Int) async throws -> TournamentPage {
        TournamentPage(events: [Tournament(id: "preview", name: "League Cup", date: .now, players: 64)], hasMore: false)
    }

    func standings(tournamentID: Tournament.ID) async throws -> [TournamentStanding] {
        [TournamentStanding(
            id: "preview-player", playerName: "Alex", placing: 1, archetypeID: "dragapult",
            archetypeName: "Dragapult", record: MatchStatistics(wins: 6, losses: 1, ties: 1)
        )]
    }
}
