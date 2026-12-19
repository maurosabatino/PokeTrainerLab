import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain

/// SQL-backed adapter for the Home dashboard aggregates. All counts are
/// language-scoped queries; no catalog rows are materialised.
struct HomeDashboardDataAdapter: HomeDashboardDataProviding {
    private let database: AppDatabase

    init(database: AppDatabase) {
        self.database = database
    }

    func aggregates(language: CardLanguage) async throws -> HomeDashboardAggregates {
        let identifier = language.identifier
        let interval = PerformanceSignpost.begin("Home.Aggregates")
        defer { PerformanceSignpost.end("Home.Aggregates", interval) }
        async let total = database.cardCount(language: identifier)
        async let owned = database.ownedCardCount(language: identifier)
        async let progress = database.seriesProgressRows(language: identifier)
        async let ownedByDeckLimit = database.ownedCopiesByDeckLimitID()
        return try await HomeDashboardAggregates(
            totalCards: total, ownedCards: owned,
            seriesProgress: progress.map {
                HomeSeriesProgressRow(seriesID: $0.seriesID, totalCards: $0.totalCards, ownedCards: $0.ownedCards)
            },
            ownedCopiesByDeckLimitID: ownedByDeckLimit
        )
    }

    func diagnostics(language: CardLanguage) async throws -> HomeDashboardDiagnostics {
        let identifier = language.identifier
        async let byProvider = database.cardCountByProvider(language: identifier)
        async let seriesCount = database.seriesCount()
        async let setsCount = database.setsCount(language: identifier)
        async let cardsCount = database.cardCount(language: identifier)
        let rows = try await database.diagnosticSetRows(language: identifier)
        try Task.checkCancellation()
        return try await HomeDashboardDiagnostics(
            seriesCount: seriesCount, setsCount: setsCount, cardsCount: cardsCount,
            cardsByProvider: byProvider, setsWithLogoCount: rows.filter(\.hasLogo).count,
            setsWithSymbolCount: rows.filter(\.hasSymbol).count,
            setsWithZeroCardsCount: rows.filter { $0.actualCount == 0 }.count,
            setsWithCountMismatchCount: rows.filter { $0.expectedCount > 0 && $0.actualCount != $0.expectedCount }.count
        )
    }
}
