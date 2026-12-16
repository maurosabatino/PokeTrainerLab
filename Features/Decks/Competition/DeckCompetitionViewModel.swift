import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class DeckCompetitionViewModel {
    private(set) var matches: [MatchRecord] = []
    private(set) var assessments: [MatchupEntry] = []
    private(set) var hasLoaded = false
    private(set) var isWorking = false
    private(set) var errorMessage: String?

    private let deckID: Deck.ID
    private let matchRepository: MatchRecordRepository
    private let matchupRepository: MatchupMatrixRepository
    private let logger: AppLogger?

    init(deckID: Deck.ID, matchRepository: MatchRecordRepository, matchupRepository: MatchupMatrixRepository, logger: AppLogger?) {
        self.deckID = deckID
        self.matchRepository = matchRepository
        self.matchupRepository = matchupRepository
        self.logger = logger
    }

    var statistics: MatchStatistics { ComputeMatchStatisticsUseCase().overall(matches: matches) }

    var byArchetype: [(name: String, stats: MatchStatistics)] {
        ComputeMatchStatisticsUseCase().byOpponentArchetype(matches: matches).entries
            .map { ($0.key.name, $0.value) }.sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
    }

    var byEvent: [(name: String, stats: MatchStatistics)] {
        ComputeMatchStatisticsUseCase().byEvent(matches: matches).entries
            .map { ($0.key, $0.value) }.sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
    }

    func load() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            async let records = matchRepository.matches(deckID: deckID)
            async let matrix = LoadDeckMatchupMatrixUseCase().execute(deckID: deckID, repository: matchupRepository)
            let (matches, matrixResult) = try await (records, matrix)
            try Task.checkCancellation()
            self.matches = matches
            assessments = matrixResult.entries
            hasLoaded = true
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Could not load deck competition data: \(error)")
            errorMessage = L10n.Decks.Competition.loadError
        }
    }

    func save(_ match: MatchRecord) async -> Bool {
        await mutate {
            try await RecordMatchUseCase().execute(match, repository: matchRepository)
            matches.removeAll { $0.id == match.id }
            matches.append(match)
            matches.sort {
                if $0.playedAt != $1.playedAt { return $0.playedAt > $1.playedAt }
                return $0.id.uuidString < $1.id.uuidString
            }
        }
    }

    func save(_ assessment: MatchupEntry) async -> Bool {
        await mutate {
            try await UpdateMatchupAssessmentUseCase().execute(assessment, repository: matchupRepository)
            assessments.removeAll {
                $0.id == assessment.id || $0.opponentArchetype.normalized == assessment.opponentArchetype.normalized
            }
            assessments.append(assessment)
            assessments.sort { $0.opponentArchetype.normalized < $1.opponentArchetype.normalized }
        }
    }

    func delete(_ match: MatchRecord) async {
        _ = await mutate {
            try await DeleteMatchUseCase().execute(matchID: match.id, repository: matchRepository)
            matches.removeAll { $0.id == match.id }
        }
    }

    func delete(_ assessment: MatchupEntry) async {
        _ = await mutate {
            try await matchupRepository.deleteEntry(id: assessment.id)
            assessments.removeAll { $0.id == assessment.id }
        }
    }

    private func mutate(_ operation: () async throws -> Void) async -> Bool {
        guard hasLoaded, !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            try await operation()
            return true
        } catch {
            logger?.error("Could not update deck competition data: \(error)")
            errorMessage = L10n.Decks.Competition.writeError
            return false
        }
    }
}
