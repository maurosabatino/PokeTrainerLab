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

            static func partialSync(obtained: Int, expected: Int) -> String {
                String(
                    format: String(localized: "collection.expansion.partial_sync"),
                    obtained, expected
                )
            }
        }
    }
}
