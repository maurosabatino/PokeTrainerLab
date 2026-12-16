import Foundation
import PokeTrainerLabDomain

/// Boundary between the Home feature and the persistence layer. The Home
/// dashboard consumes language-scoped aggregates only; it never loads the
/// whole catalog. The adapter in `App/` is backed by SQL aggregates.
struct HomeDiagnosticSetRow: Sendable, Hashable {
    let setCode: String
    let setName: String
    let abbreviation: String
    let seriesID: String
    let expectedCount: Int
    let actualCount: Int
    let hasLogo: Bool
    let hasSymbol: Bool
}

struct HomeSeriesProgressRow: Sendable, Hashable {
    let seriesID: String
    let totalCards: Int
    let ownedCards: Int
}

struct HomeDashboardAggregates: Sendable {
    let cardsByLanguage: [String: Int]
    let cardsByProvider: [String: Int]
    let seriesCount: Int
    let setsCount: Int
    let diagnosticSetRows: [HomeDiagnosticSetRow]
    let totalCards: Int
    let ownedCards: Int
    let seriesProgress: [HomeSeriesProgressRow]
    let featuredSetCode: String?
    let ownedCopiesByDeckLimitID: [String: Int]
}

protocol HomeDashboardDataProviding: Sendable {
    func aggregates(language: CardLanguage) async throws -> HomeDashboardAggregates
}
