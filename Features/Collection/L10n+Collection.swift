extension L10n {
    enum Collection {
        static let progressOwned = String(localized: "collection.progress_owned")
        static let selectionInstruction = String(localized: "collection.selection_instruction")
        static let selectCardsAccessibility = String(localized: "collection.accessibility.select_cards")
        static let viewOptionsAccessibility = String(localized: "collection.accessibility.view_options")
        static let loadError = String(localized: "collection.load_error")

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
