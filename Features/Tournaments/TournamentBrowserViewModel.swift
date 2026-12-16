import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class TournamentBrowserViewModel {
    private(set) var events: [Tournament] = []
    private(set) var hasMore = true
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private var nextPage = 1

    private let repository: TournamentRepository
    private let logger: AppLogger?

    init(repository: TournamentRepository, logger: AppLogger?) {
        self.repository = repository
        self.logger = logger
    }

    func loadNextPage() async {
        guard hasMore, !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let page = try await repository.tournaments(page: nextPage)
            try Task.checkCancellation()
            var seen = Set(events.map(\.id))
            events += page.events.filter { seen.insert($0.id).inserted }
            hasMore = page.hasMore
            nextPage += 1
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Tournament page load failed: \(error)")
            errorMessage = L10n.Tournaments.loadError
        }
    }
}

@Observable
@MainActor
final class TournamentResultsViewModel {
    private(set) var standings: [TournamentStanding] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var loaded = false

    private let repository: TournamentRepository
    private let logger: AppLogger?

    init(repository: TournamentRepository, logger: AppLogger?) {
        self.repository = repository
        self.logger = logger
    }

    func load(event: Tournament) async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let standings = try await repository.standings(tournamentID: event.id)
            try Task.checkCancellation()
            self.standings = standings.filter { $0.placing != nil }
            loaded = true
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Tournament standings load failed: \(error)")
            errorMessage = L10n.Tournaments.loadError
        }
    }
}
