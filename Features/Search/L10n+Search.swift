extension L10n {
    enum Search {
        static let prompt = String(localized: "search.prompt")
        static let artistPrompt = String(localized: "search.artist_prompt")
        static let showMore = String(localized: "search.show_more")

        static func resultsShowing(shown: Int, total: Int) -> String {
            String(format: String(localized: "search.results_showing"), Int64(shown), Int64(total))
        }
        static let loadingCards = String(localized: "search.loading_cards")
        static let loadErrorTitle = String(localized: "search.load_error_title")
        static let idleTitle = String(localized: "search.idle_title")
        static let idleDescription = String(localized: "search.idle_description")

        static func resultsCount(_ count: Int) -> String {
            String(format: String(localized: "search.results_count"), Int64(count))
        }

        /// Declares the result cap: shown count, total matches, and the
        /// invitation to narrow the query instead of scrolling forever.
        static func resultsTruncated(shown: Int, total: Int) -> String {
            String(
                format: String(localized: "search.results_truncated"),
                Int64(shown), Int64(total)
            )
        }

        enum Filters {
            static let title = String(localized: "search.filters.title")
            static let subtitle = String(localized: "search.filters.subtitle")

            static func active(_ count: Int) -> String {
                String(format: String(localized: "search.filters.active_format"), Int64(count))
            }
        }
        static let loadError = String(localized: "search.load_error")
        static let formatTitle = String(localized: "search.format.title")
        static let formatAll = String(localized: "search.format.all")
        static let formatStandard = String(localized: "search.format.standard")
        static let formatExpanded = String(localized: "search.format.expanded")
        static let expansionsTitle = String(localized: "search.expansions_title")
        static let decksTitle = String(localized: "search.decks_title")
        static let pokedexTitle = String(localized: "search.pokedex_title")
        static let eventsTitle = String(localized: "search.events_title")
        static let cardsTitle = String(localized: "search.cards_title")
        static let filtersAccessibility = String(localized: "search.accessibility.filters")

        static func filtersActiveAccessibility(count: Int) -> String {
            String(
                format: String(localized: "search.accessibility.filters_active"),
                Int64(count)
            )
        }
    }
}
