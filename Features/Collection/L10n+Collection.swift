extension L10n {
    enum Collection {
        static let progressOwned = String(localized: "collection.progress_owned")
        static let selectionInstruction = String(localized: "collection.selection_instruction")
        static let selectCardsAccessibility = String(localized: "collection.accessibility.select_cards")
        static let viewOptionsAccessibility = String(localized: "collection.accessibility.view_options")
        static let loadError = String(localized: "collection.load_error")
        static let searchPrompt = String(localized: "collection.search_prompt")
        static let sort = String(localized: "collection.sort")
        static let optionsViewSubtitle = String(localized: "collection.options.view_subtitle")
        static let optionsSortSubtitle = String(localized: "collection.options.sort_subtitle")
        static let optionsFiltersSubtitle = String(localized: "collection.options.filters_subtitle")
        static let optionsActiveFilter = String(localized: "collection.options.active_filter")
        static let expansionSearchPrompt = String(localized: "collection.expansion.search_prompt")
        static let preparingCards = String(localized: "collection.expansion.preparing_cards")
        static let filterCardType = String(localized: "collection.filter.card_type")
        static let filterAll = String(localized: "collection.filter.all")
        static let filterTrainer = String(localized: "collection.filter.trainer")
        static let filterSupporter = String(localized: "collection.filter.supporter")
        static let filterItem = String(localized: "collection.filter.item")
        static let filterStadium = String(localized: "collection.filter.stadium")
        static let filterTool = String(localized: "collection.filter.tool")
        static let filterGameplay = String(localized: "collection.filter.gameplay")
        static let filterAbility = String(localized: "collection.filter.ability")
        static let filterAttacks = String(localized: "collection.filter.attacks")
        static let filterHighDamage = String(localized: "collection.filter.high_damage")
        static let filterFreeRetreat = String(localized: "collection.filter.free_retreat")

        static func optionsActiveFilters(_ count: Int) -> String {
            String(format: String(localized: "collection.options.active_filters"), Int64(count))
        }

        enum Catalog {
            static let expansionSection = String(localized: "collection.catalog.expansion_section")
            static let mainSection = String(localized: "collection.catalog.main_section")
            static let classicSection = String(localized: "collection.catalog.classic_section")

            static let international = String(localized: "collection.catalog.international")
            static let japanese = String(localized: "collection.catalog.japanese")
            static let scopeAccessibility = String(localized: "collection.catalog.scope_accessibility")
        }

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

            enum OwnershipFilter {
                static let owned = String(localized: "collection.expansion.ownership_filter.owned")
                static let missing = String(localized: "collection.expansion.ownership_filter.missing")
                static let accessibility = String(
                    localized: "collection.expansion.ownership_filter.accessibility"
                )
            }

            enum Stats {
                static let title = String(localized: "collection.expansion.stats.title")
                static let completion = String(localized: "collection.expansion.stats.completion")
                static let copies = String(localized: "collection.expansion.stats.copies")
                static let rarity = String(localized: "collection.expansion.stats.rarity")
                static let types = String(localized: "collection.expansion.stats.types")
                static let illustrators = String(localized: "collection.expansion.stats.illustrators")
            }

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
