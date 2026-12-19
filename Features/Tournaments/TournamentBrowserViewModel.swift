import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class TournamentBrowserViewModel {
    private(set) var format: TournamentFormat = .standard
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

    func selectFormat(_ format: TournamentFormat) async {
        guard format != self.format else { return }
        self.format = format
        events = []
        hasMore = true
        nextPage = 1
        await loadNextPage()
    }

    func loadNextPage() async {
        guard hasMore, !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        // If the format changes mid-load, discard the stale page and load
        // the first page of the newly selected format instead.
        while true {
            let requestedFormat = format
            do {
                let page = try await repository.tournaments(format: requestedFormat, page: nextPage)
                try Task.checkCancellation()
                guard requestedFormat == format else { continue }
                var seen = Set(events.map(\.id))
                events += page.events.filter { seen.insert($0.id).inserted }
                hasMore = page.hasMore
                nextPage += 1
                return
            } catch is CancellationError {
                return
            } catch {
                guard requestedFormat == format else { continue }
                logger?.error("Tournament page load failed: \(error)")
                errorMessage = L10n.Tournaments.loadError
                return
            }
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
