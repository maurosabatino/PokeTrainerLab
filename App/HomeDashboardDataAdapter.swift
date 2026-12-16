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
        async let byLanguage = database.cardCountByLanguage()
        async let byProvider = database.cardCountByProvider(language: identifier)
        async let seriesCount = database.seriesCount()
        async let setsCount = database.setsCount(language: identifier)
        async let diagnosticRows = database.diagnosticSetRows(language: identifier)
        async let ownedCards = database.ownedCardCount(language: identifier)
        async let seriesProgress = database.seriesProgressRows(language: identifier)
        async let featuredSetCode = database.featuredSetCode(language: identifier)
        async let ownedByDeckLimit = database.ownedCopiesByDeckLimitID()

        let cardsByLanguage = try await byLanguage
        return HomeDashboardAggregates(
            cardsByLanguage: cardsByLanguage,
            cardsByProvider: try await byProvider,
            seriesCount: try await seriesCount,
            setsCount: try await setsCount,
            diagnosticSetRows: try await diagnosticRows.map {
                HomeDiagnosticSetRow(
                    setCode: $0.setCode, setName: $0.setName, abbreviation: $0.abbreviation,
                    seriesID: $0.seriesID, expectedCount: $0.expectedCount,
                    actualCount: $0.actualCount, hasLogo: $0.hasLogo, hasSymbol: $0.hasSymbol
                )
            },
            totalCards: cardsByLanguage[identifier] ?? 0,
            ownedCards: try await ownedCards,
            seriesProgress: try await seriesProgress.map {
                HomeSeriesProgressRow(
                    seriesID: $0.seriesID, totalCards: $0.totalCards, ownedCards: $0.ownedCards
                )
            },
            featuredSetCode: try await featuredSetCode,
            ownedCopiesByDeckLimitID: try await ownedByDeckLimit
        )
    }
}
