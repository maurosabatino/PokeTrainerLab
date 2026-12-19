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

        /// Home B dashboard strings. Keys are `home.dashboard.*`; the
        /// xcstrings entries land with the parent merge (6 languages).
        enum Dashboard {
            static let heroEmptyMessage = String(
                localized: "home.dashboard.hero_empty_message"
            )
            static let heroArtworkUnavailable = String(
                localized: "home.dashboard.hero_artwork_unavailable"
            )
            static let alertsTitle = String(localized: "home.dashboard.alerts_title")
            static let alertsEmpty = String(localized: "home.dashboard.alerts_empty")
            static let alertsWatchlistUnchecked = String(
                localized: "home.dashboard.alerts_watchlist_unchecked"
            )
            static let upcomingTitle = String(localized: "home.dashboard.upcoming_title")
            static let sectionUnavailable = String(
                localized: "home.dashboard.section_unavailable"
            )
            static let collectionEmpty = String(
                localized: "home.dashboard.collection_empty"
            )
            static let matchesTitle = String(localized: "home.dashboard.matches_title")
            static let matchesScoreRate = String(
                localized: "home.dashboard.matches_score_rate"
            )
            static let matchesAxisMatch = String(
                localized: "home.dashboard.matches_axis_match"
            )
            static let matchesUnknownOpponent = String(
                localized: "home.dashboard.matches_unknown_opponent"
            )

            /// Greeting for the time of day, with the profile name when
            /// the player set one and without it otherwise.
            static func greeting(period: HomeGreetingPeriod, name: String) -> String {
                switch (period, name.isEmpty) {
                case (.morning, true):
                    String(localized: "home.dashboard.greeting_morning")
                case (.morning, false):
                    String(
                        format: String(localized: "home.dashboard.greeting_morning_named"),
                        name
                    )
                case (.afternoon, true):
                    String(localized: "home.dashboard.greeting_afternoon")
                case (.afternoon, false):
                    String(
                        format: String(localized: "home.dashboard.greeting_afternoon_named"),
                        name
                    )
                case (.evening, true):
                    String(localized: "home.dashboard.greeting_evening")
                case (.evening, false):
                    String(
                        format: String(localized: "home.dashboard.greeting_evening_named"),
                        name
                    )
                case (.night, true):
                    String(localized: "home.dashboard.greeting_night")
                case (.night, false):
                    String(
                        format: String(localized: "home.dashboard.greeting_night_named"),
                        name
                    )
                }
            }

            static func deckProgress(owned: Int, total: Int) -> String {
                String(
                    format: String(localized: "home.dashboard.deck_progress"),
                    owned, total
                )
            }

            static func heroAccessibility(deckName: String, owned: Int, total: Int) -> String {
                String(
                    format: String(localized: "home.dashboard.hero_accessibility"),
                    deckName, owned, total
                )
            }

            static func watchAlertDetail(price: String, threshold: String) -> String {
                String(
                    format: String(localized: "home.dashboard.watch_alert_detail"),
                    price, threshold
                )
            }

            static func collectionAccessibility(
                owned: Int, total: Int, percent: String
            ) -> String {
                String(
                    format: String(localized: "home.dashboard.collection_accessibility"),
                    owned, total, percent
                )
            }

            static func matchesRecentCount(_ count: Int) -> String {
                String(
                    format: String(localized: "home.dashboard.matches_recent_count"),
                    count
                )
            }

            static func matchesChartAccessibility(record: String, rate: String) -> String {
                String(
                    format: String(
                        localized: "home.dashboard.matches_chart_accessibility"
                    ),
                    record, rate
                )
            }
        }
    }
}
