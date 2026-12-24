import Foundation
import PokeTrainerLabDomain

/// Boundary between the Home feature and the persistence layer. The Home
/// dashboard consumes language-scoped aggregates only; it never loads the
/// whole catalog. The adapter in `App/` is backed by SQL aggregates.
struct HomeDashboardDiagnostics: Sendable {
    let seriesCount: Int
    let setsCount: Int
    let cardsCount: Int
    let cardsByProvider: [String: Int]
    let setsWithLogoCount: Int
    let setsWithSymbolCount: Int
    let setsWithZeroCardsCount: Int
    let setsWithCountMismatchCount: Int
}

struct HomeSeriesProgressRow: Sendable, Hashable {
    let seriesID: String
    let totalCards: Int
    let ownedCards: Int
}

struct HomeDashboardAggregates: Sendable {
    let totalCards: Int
    let ownedCards: Int
    let seriesProgress: [HomeSeriesProgressRow]
    let ownedCopiesByDeckLimitID: [String: Int]
}

protocol HomeDashboardDataProviding: Sendable {
    func diagnostics(language: CardLanguage) async throws -> HomeDashboardDiagnostics
    func aggregates(language: CardLanguage) async throws -> HomeDashboardAggregates
}
