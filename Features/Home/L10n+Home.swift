import Foundation

extension L10n {
    enum Home {
        static let title = String(localized: "home.title")
        static let subtitle = String(localized: "home.subtitle")
        static let recordsHeader = String(localized: "home.records_header")
        static let competitiveOverview = String(localized: "home.competitive_overview")
        static let deckStatistics = String(localized: "home.deck_statistics")
        static let deckStatisticsComingSoon = String(localized: "home.deck_statistics_coming_soon")
        static let metaSnapshot = String(localized: "home.meta_snapshot")
        static let metaSnapshotComingSoon = String(localized: "home.meta_snapshot_coming_soon")
        static let comingSoon = String(localized: "home.coming_soon")
        static func validationIssues(_ count: Int) -> String {
            String(format: String(localized: "home.validation_issues"), count)
        }
    }
}
