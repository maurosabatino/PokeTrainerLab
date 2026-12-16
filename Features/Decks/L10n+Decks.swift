import PokeTrainerLabDomain

extension L10n {
    enum Decks {
        static let emptyDescription = String(localized: "decks.empty_description")
        static let loadError = String(localized: "decks.load_error")
        static let deleteError = String(localized: "decks.delete_error")

        enum Detail {
            static let copied = String(localized: "decks.detail.copied")
            static let loadError = String(localized: "decks.detail.load_error")
            static let missingCardsHeader = String(localized: "decks.detail.missing_cards_header")
            static let illegal = String(localized: "decks.detail.illegal")
            static let totalCards = String(localized: "decks.detail.total_cards")
            static let pokemon = String(localized: "decks.detail.pokemon")
            static let trainer = String(localized: "decks.detail.trainer")
            static let energy = String(localized: "decks.detail.energy")
            static let validationSection = String(localized: "decks.detail.validation_section")
            static let validDeck = String(localized: "decks.detail.valid_deck")
            static let alternativePrintingsHeader = String(
                localized: "decks.detail.alternative_printings_header"
            )

            static func alternativePrinting(
                setAbbreviation: String,
                collectorNumber: String,
                ownedCopies: Int
            ) -> String {
                String(
                    format: String(localized: "decks.detail.alternative_printing_owned"),
                    setAbbreviation,
                    collectorNumber,
                    ownedCopies
                )
            }
        }

        enum Import {
            static let listSectionTitle = String(localized: "decks.import.list_section_title")
            static let supportedFormatsTitle = String(localized: "decks.import.supported_formats_title")
            static let formatPtcgl = String(localized: "decks.import.format_ptcgl")
            static let formatItalian = String(localized: "decks.import.format_italian")
        }

        enum Section {
            static let pokemon = String(localized: "decks.section.pokemon")
            static let trainer = String(localized: "decks.section.trainer")
            static let energy = String(localized: "decks.section.energy")
            static let unknown = String(localized: "decks.section.unknown")
        }
    }
}

extension DeckSection {
    var displayName: String {
        switch self {
        case .pokemon: L10n.Decks.Section.pokemon
        case .trainer: L10n.Decks.Section.trainer
        case .energy: L10n.Decks.Section.energy
        case .unknown: L10n.Decks.Section.unknown
        }
    }
}
