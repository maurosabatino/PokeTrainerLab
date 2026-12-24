import Foundation
import Observation
import PokeTrainerLabDomain

/// Real numbers behind the Home competitive overview: the active deck's
/// recorded results (4.2) and the top archetype of the most recent
/// Limitless Standard event with published standings (5.3, single-event
/// sample — the full 30-day snapshot stays one tap away in Metagame).
@Observable
@MainActor
final class HomeCompetitionOverviewViewModel {
    struct LoadRequest {
        let deckID: Deck.ID?
        let matchRepository: (any MatchRecordRepository)?
        let tournamentRepository: TournamentRepository?
        let logger: AppLogger?
    }

    private(set) var deckStatistics: MatchStatistics?
    private(set) var metaTopArchetype: MetagameArchetype?
    private(set) var metaTopShare: Double?
    private(set) var metaEventName: String?

    func load(_ request: LoadRequest) async {
        await loadDeckStatistics(request)
        await loadMeta(request)
    }

    private func loadDeckStatistics(_ request: LoadRequest) async {
        guard let deckID = request.deckID, let repository = request.matchRepository else {
            deckStatistics = nil
            return
        }
        do {
            let matches = try await repository.matches(deckID: deckID)
            try Task.checkCancellation()
            deckStatistics = ComputeMatchStatisticsUseCase().overall(matches: matches)
        } catch is CancellationError {
            return
        } catch {
            request.logger?.error("Home deck statistics load failed: \(error)")
            deckStatistics = nil
        }
    }

    private func loadMeta(_ request: LoadRequest) async {
        guard let repository = request.tournamentRepository else { return }
        do {
            let page = try await repository.tournaments(format: .standard, page: 1)
            let candidates = page.events.sorted { $0.date > $1.date }.prefix(3)
            for event in candidates {
                try Task.checkCancellation()
                let standings = try await repository.standings(tournamentID: event.id)
                let snapshot = BuildMetagameUseCase().execute(
                    samples: [(event: event, standings: standings)], requestedEvents: 1
                )
                guard let top = snapshot.archetypes.first else { continue }
                metaTopArchetype = top
                metaTopShare = snapshot.share(players: top.players)
                metaEventName = event.name
                return
            }
        } catch is CancellationError {
            return
        } catch {
            request.logger?.warning("Home meta snapshot load failed: \(error)")
        }
    }
}
