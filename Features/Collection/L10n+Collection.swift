extension L10n {
    enum Collection {
        static let progressOwned = String(localized: "collection.progress_owned")
        static let selectionInstruction = String(localized: "collection.selection_instruction")
        static let selectCardsAccessibility = String(localized: "collection.accessibility.select_cards")
        static let viewOptionsAccessibility = String(localized: "collection.accessibility.view_options")
        static let loadError = String(localized: "collection.load_error")
        static let searchPrompt = String(localized: "collection.search_prompt")
        static let sort = String(localized: "collection.sort")

        enum State {
            static let loadExpansionsError = String(localized: "collection.state.load_expansions_error")
            static let noExpansionsTitle = String(localized: "collection.state.no_expansions_title")
            static let noExpansionsMessage = String(localized: "collection.state.no_expansions_message")
            static let downloadingImages = String(localized: "collection.state.downloading_images")

            static func metadataProgress(loaded: Int, total: Int) -> String {
                String(
                    format: String(localized: "collection.state.metadata_progress"),
                    Int64(loaded), Int64(total)
                )
            }

            static func setsProgress(completed: Int, total: Int) -> String {
                String(format: String(localized: "collection.state.sets_progress"), Int64(completed), Int64(total))
            }

            static func searchResultsSummary(results: Int, expansions: Int) -> String {
                String(
                    format: String(localized: "collection.state.search_results_summary"),
                    Int64(results), Int64(expansions)
                )
            }

            static func partialDetailsSummary(expansions: Int) -> String {
                String(format: String(localized: "collection.state.partial_details_summary"), Int64(expansions))
            }

            static func expansionsAvailable(_ count: Int) -> String {
                String(format: String(localized: "collection.state.expansions_available"), Int64(count))
            }
        }

        enum Sort {
            static let releaseDate = String(localized: "collection.sort.release_date")
            static let name = String(localized: "collection.sort.name")
        }

        enum Expansion {
            static let loadError = String(localized: "collection.expansion.load_error")
            static let updateError = String(localized: "collection.expansion.update_error")
            static let retrySync = String(localized: "collection.expansion.retry_sync")
            static let competitiveTitle = String(localized: "collection.expansion.competitive_title")
            static let competitiveSubtitle = String(localized: "collection.expansion.competitive_subtitle")
            static let competitiveOnly = String(localized: "collection.expansion.competitive_only")
            static let loadErrorTitle = String(localized: "collection.expansion.load_error_title")
            static let noCardsTitle = String(localized: "collection.expansion.no_cards_title")
            static let noCardsMessage = String(localized: "collection.expansion.no_cards_message")
            static let downloadingCards = String(localized: "collection.expansion.downloading_cards")
            static let add = String(localized: "collection.expansion.add")
            static let offlineImagesToggle = String(localized: "collection.expansion.offline_images_toggle")
            static let offlineImagesNote = String(localized: "collection.expansion.offline_images_note")
            static let prefetchingImages = String(localized: "collection.expansion.prefetching_images")

            static func offlineImagesEstimate(_ size: String) -> String {
                String(format: String(localized: "collection.expansion.offline_images_estimate"), size)
            }

            static func inDecks(_ copies: Int) -> String {
                String(format: String(localized: "collection.expansion.in_decks"), Int64(copies))
            }

            static func inDecksAccessibility(copies: Int, decks: String) -> String {
                String(
                    format: String(localized: "collection.expansion.in_decks_accessibility"),
                    Int64(copies), decks
                )
            }

            static func partialSync(obtained: Int, expected: Int) -> String {
                String(
                    format: String(localized: "collection.expansion.partial_sync"),
                    obtained, expected
                )
            }
        }
    }
}
