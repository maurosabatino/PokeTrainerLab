import PokeTrainerLabDomain

extension L10n {
    enum Decks {
        static let emptyDescription = String(localized: "decks.empty_description")

        enum Detail {
            static let copied = String(localized: "decks.detail.copied")
            static let missingCardsHeader = String(localized: "decks.detail.missing_cards_header")
            static let illegal = String(localized: "decks.detail.illegal")
            static let totalCards = String(localized: "decks.detail.total_cards")
            static let pokemon = String(localized: "decks.detail.pokemon")
            static let trainer = String(localized: "decks.detail.trainer")
            static let energy = String(localized: "decks.detail.energy")
            static let validationSection = String(localized: "decks.detail.validation_section")
            static let validDeck = String(localized: "decks.detail.valid_deck")
        }

        enum HandSimulator {
            static let section = String(localized: "decks.hand_simulator.section")
            static let reshuffle = String(localized: "decks.hand_simulator.reshuffle")
            static let drawNext = String(localized: "decks.hand_simulator.draw_next")
            static let mulligan = String(localized: "decks.hand_simulator.mulligan")
            static let ambiguousBasic = String(localized: "decks.hand_simulator.ambiguous_basic")
            static let basicInHand = String(localized: "decks.hand_simulator.basic_in_hand")
            static let basicBadge = String(localized: "decks.hand_simulator.basic_badge")
            static let cardsInHand = String(localized: "decks.hand_simulator.cards_in_hand")
            static let cardsInDeck = String(localized: "decks.hand_simulator.cards_in_deck")
            static let emptyDeck = String(localized: "decks.hand_simulator.empty_deck")
            static let assumption = String(localized: "decks.hand_simulator.assumption")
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
