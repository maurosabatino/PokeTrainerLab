import Foundation

extension L10n {
    enum Home {
        static let title = String(localized: "home.title")
        static let subtitle = String(localized: "home.subtitle")
        static let recordsHeader = String(localized: "home.records_header")
        static let competitiveOverview = String(localized: "home.competitive_overview")
        static let deckStatistics = String(localized: "home.deck_statistics")
        static let metaSnapshot = String(localized: "home.meta_snapshot")
        static let noRecordedMatches = String(localized: "home.no_recorded_matches")

        static func metaTop(archetype: String, share: String, event: String) -> String {
            String(format: String(localized: "home.meta_top"), archetype, share, event)
        }
        static func validationIssues(_ count: Int) -> String {
            String(format: String(localized: "home.validation_issues"), count)
        }
    }
}
