import Foundation
import PokeTrainerLabDomain

extension L10n {
    enum Tournaments {
        static let archetypes = String(localized: "tournaments.archetypes")
        static let assessed = String(localized: "tournaments.assessed")
        static let comparison = String(localized: "tournaments.comparison")
        static let comparisonError = String(localized: "tournaments.comparison_error")
        static let comparisonExplanation = String(localized: "tournaments.comparison_explanation")
        static let format = String(localized: "tournaments.format")
        static let loadError = String(localized: "tournaments.load_error")
        static let loadMore = String(localized: "tournaments.load_more")
        static let meta = String(localized: "tournaments.meta")
        static let noDecklist = String(localized: "tournaments.no_decklist")
        static let noEvents = String(localized: "tournaments.no_events")
        static let noStandings = String(localized: "tournaments.no_standings")
        static let openSource = String(localized: "tournaments.open_source")
        static let paper = String(localized: "tournaments.paper")
        static let previewDecklist = String(localized: "tournaments.preview_decklist")
        static let rk9 = String(localized: "tournaments.rk9")
        static let rk9Info = String(localized: "tournaments.rk9_info")
        static let sampleExplanation = String(localized: "tournaments.sample_explanation")
        static let showAll = String(localized: "tournaments.show_all")
        static let source = String(localized: "tournaments.source")
        static let standings = String(localized: "tournaments.standings")
        static let title = String(localized: "tournaments.title")
        static let topEight = String(localized: "tournaments.top_eight")
        static let unassessed = String(localized: "tournaments.unassessed")
        static let winRate = String(localized: "tournaments.win_rate")

        static func formatName(_ format: TournamentFormat) -> String {
            switch format {
            case .standard: String(localized: "tournaments.format_standard")
            case .expanded: String(localized: "tournaments.format_expanded")
            case .gymLeaderChallenge: String(localized: "tournaments.format_glc")
            }
        }

        static func players(_ count: Int) -> String {
            String(format: String(localized: "tournaments.players"), count)
        }

        static func sampleCount(_ included: Int, _ requested: Int) -> String {
            String(format: String(localized: "tournaments.sample_count"), included, requested)
        }
    }
}
