import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class MetagameViewModel {
    private(set) var snapshot: MetagameSnapshot?
    private(set) var assessments: [MatchupEntry] = []
    private(set) var matchupError: String?
    private(set) var errorMessage: String?
    private(set) var isLoading = false

    private let repository: TournamentRepository
    private let matchupRepository: MatchupMatrixRepository?
    private let logger: AppLogger?

    init(repository: TournamentRepository, matchupRepository: MatchupMatrixRepository?, logger: AppLogger?) {
        self.repository = repository
        self.matchupRepository = matchupRepository
        self.logger = logger
    }

    func load(deckID: Deck.ID?, now: Date = Date()) async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        matchupError = nil
        defer { isLoading = false }
        do {
            try await loadSnapshot(now: now)
            if let deckID, let matchupRepository {
                try await loadAssessments(deckID: deckID, repository: matchupRepository)
            }
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Metagame load failed: \(error)")
            errorMessage = L10n.Tournaments.loadError
        }
    }

    private func loadSnapshot(now: Date) async throws {
        let start = now.addingTimeInterval(-30 * 24 * 60 * 60)
        let events = try await recentEvents(since: start, now: now)
        let sampleLimit = 12
        let candidates = Self.candidates(from: events, window: start...now, limit: 18)
        let outcome = try await collectSamples(candidates: Array(candidates), sampleLimit: sampleLimit)
        try Task.checkCancellation()
        if outcome.samples.isEmpty, let lastFailure = outcome.lastFailure { throw lastFailure }
        snapshot = BuildMetagameUseCase().execute(
            samples: outcome.samples, requestedEvents: min(candidates.count, sampleLimit)
        )
    }

    private func recentEvents(since start: Date, now: Date) async throws -> [Tournament] {
        let first = try await repository.tournaments(page: 1)
        var events = first.events
        if first.hasMore && (events.last?.date ?? now) >= start {
            do {
                events += try await repository.tournaments(page: 2).events
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                logger?.warning("Metagame second tournament page unavailable: \(error)")
            }
        }
        return events
    }

    private static func candidates(
        from events: [Tournament], window: ClosedRange<Date>, limit: Int
    ) -> ArraySlice<Tournament> {
        var seen = Set<Tournament.ID>()
        return events.filter { event in
            window.contains(event.date) && seen.insert(event.id).inserted
        }.sorted {
            if $0.players != $1.players { return $0.players > $1.players }
            return $0.date > $1.date
        }.prefix(limit)
    }

    private struct SampleOutcome {
        let samples: [(event: Tournament, standings: [TournamentStanding])]
        let lastFailure: (any Error)?
    }

    private func collectSamples(candidates: [Tournament], sampleLimit: Int) async throws -> SampleOutcome {
        var samples: [(event: Tournament, standings: [TournamentStanding])] = []
        var lastFailure: (any Error)?
        for event in candidates {
            if samples.count == sampleLimit { break }
            try Task.checkCancellation()
            do {
                let standings = try await repository.standings(tournamentID: event.id)
                if standings.contains(where: { $0.placing != nil }) { samples.append((event, standings)) }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                logger?.warning("Metagame standings unavailable for event \(event.id): \(error)")
                lastFailure = error
            }
        }
        return SampleOutcome(samples: samples, lastFailure: lastFailure)
    }

    private func loadAssessments(deckID: Deck.ID, repository: MatchupMatrixRepository) async throws {
        do {
            let entries = try await repository.entries(deckID: deckID)
            try Task.checkCancellation()
            assessments = entries
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            logger?.error("Metagame matchup matrix load failed: \(error)")
            matchupError = L10n.Tournaments.comparisonError
        }
    }
}
