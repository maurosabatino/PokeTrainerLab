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

        enum Builder {
            static let addCard = String(localized: "decks.builder.add_card")
            static let searchPrompt = String(localized: "decks.builder.search_prompt")
            static let searchIdle = String(localized: "decks.builder.search_idle")
            static let inDeck = String(localized: "decks.builder.in_deck")
            static let done = String(localized: "decks.builder.done")
            static let removeCard = String(localized: "decks.builder.remove_card")
            static let decreaseQuantity = String(localized: "decks.builder.decrease_quantity")
            static let increaseQuantity = String(localized: "decks.builder.increase_quantity")
            static let copyLimitReached = String(localized: "decks.builder.copy_limit_reached")
            static let saveFailed = String(localized: "decks.builder.save_failed")
            static let emptyDeck = String(localized: "decks.builder.empty_deck")
        }

        enum Create {
            static let newDeck = String(localized: "decks.create.new_deck")
            static let namePlaceholder = String(localized: "decks.create.name_placeholder")
            static let create = String(localized: "decks.create.create")
            static let cancel = String(localized: "decks.create.cancel")
            static let failed = String(localized: "decks.create.failed")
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
