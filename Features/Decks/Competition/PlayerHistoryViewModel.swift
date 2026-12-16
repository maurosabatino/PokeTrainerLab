import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class PlayerHistoryViewModel {
    struct Month: Identifiable {
        let id: Date
        let stats: MatchStatistics
    }

    struct DeckResult: Identifiable {
        let id: Deck.ID
        let name: String
        let stats: MatchStatistics
    }

    private(set) var overall = MatchStatistics.empty
    private(set) var months: [Month] = []
    private(set) var byDeck: [DeckResult] = []
    private(set) var byFormat: [(format: DeckFormat, stats: MatchStatistics)] = []
    private(set) var byEvent: [(name: String, stats: MatchStatistics)] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let repository: MatchRecordRepository
    private let deckRepository: DeckRepository
    private let logger: AppLogger?

    init(repository: MatchRecordRepository, deckRepository: DeckRepository, logger: AppLogger?) {
        self.repository = repository
        self.deckRepository = deckRepository
        self.logger = logger
    }

    func load(calendar: Calendar = .current) async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let records = repository.matches()
            async let savedDecks = deckRepository.decks()
            let (matches, decks) = try await (records, savedDecks)
            try Task.checkCancellation()
            let calculator = ComputeMatchStatisticsUseCase()
            let names = Dictionary(decks.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
            overall = calculator.overall(matches: matches)
            months = Dictionary(grouping: matches) {
                calendar.dateInterval(of: .month, for: $0.playedAt)?.start ?? $0.playedAt
            }.map { Month(id: $0.key, stats: calculator.overall(matches: $0.value)) }.sorted { $0.id < $1.id }
            byDeck = calculator.byDeck(matches: matches).entries.compactMap { id, stats in
                names[id].map { DeckResult(id: id, name: $0, stats: stats) }
            }.sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
            let formats = calculator.byFormat(matches: matches).entries
            byFormat = DeckFormat.allCases.compactMap { format in formats[format].map { (format, $0) } }
            byEvent = calculator.byEvent(matches: matches).entries.map { ($0.key, $0.value) }.sorted { $0.name < $1.name }
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Could not load player history: \(error)")
            errorMessage = L10n.Decks.Competition.loadError
        }
    }
}
