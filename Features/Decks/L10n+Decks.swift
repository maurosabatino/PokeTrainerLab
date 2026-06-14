extension L10n {
    enum Decks {
        static let emptyDescription = String(localized: "decks.empty_description")

        enum Detail {
            static let copied = String(localized: "decks.detail.copied")
            static let missingCardsHeader = String(localized: "decks.detail.missing_cards_header")
            static let illegal = String(localized: "decks.detail.illegal")
        }

        enum Import {
            static let listSectionTitle = String(localized: "decks.import.list_section_title")
        }
    }
}
