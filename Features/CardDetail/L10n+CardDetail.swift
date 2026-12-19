extension L10n {
    enum CardDetail {
        static let average30 = String(localized: "card_detail.pricing.average30")
        static let average7 = String(localized: "card_detail.pricing.average7")
        static let averagePrice = String(localized: "card_detail.pricing.averagePrice")
        static let lowPrice = String(localized: "card_detail.pricing.lowPrice")
        static let marketPrice = String(localized: "card_detail.pricing.marketPrice")
        static let pricingError = String(localized: "card_detail.pricing.pricingError")
        static let noPrices = String(localized: "card_detail.pricing.noPrices")
        static let pricingScope = String(localized: "card_detail.pricing.pricingScope")
        static let refreshPrices = String(localized: "card_detail.pricing.refreshPrices")
        static let pricesTitle = String(localized: "card_detail.pricing.pricesTitle")
        static let trainerDetailsTitle = String(localized: "card_detail.trainer_details_title")
        static let pokemonDetailsTitle = String(localized: "card_detail.pokemon_details_title")
        static let metadataTitle = String(localized: "card_detail.metadata_title")
        static let addToFavorites = String(localized: "card_detail.accessibility.add_favorites")
        static let removeFromFavorites = String(localized: "card_detail.accessibility.remove_favorites")
        static let openFullscreen = String(localized: "card_detail.accessibility.open_fullscreen")

        static let fullscreenZoomIn = String(localized: "card_detail.fullscreen.zoom_in")
        static let fullscreenZoomOut = String(localized: "card_detail.fullscreen.zoom_out")
        static let fullscreenNextVariant = String(localized: "card_detail.fullscreen.next_variant")
        static let fullscreenPreviousVariant = String(localized: "card_detail.fullscreen.previous_variant")
        static let fullscreenVariants = String(localized: "card_detail.fullscreen.variants")
        static let fullscreenHint = String(localized: "card_detail.fullscreen.hint")

        static func fullscreenZoomValue(_ percent: Int) -> String {
            String(format: String(localized: "card_detail.fullscreen.zoom_value"), percent)
        }

        static let printings = String(localized: "card_detail.layout.printings")
        static let rules = String(localized: "card_detail.layout.rules")
        static let ownedCopies = String(localized: "card_detail.layout.ownedCopies")
        static let statistics = String(localized: "card_detail.layout.statistics")
        static let hp = String(localized: "card_detail.layout.hp")
        static let type = String(localized: "card_detail.layout.type")
        static let weakness = String(localized: "card_detail.layout.weakness")
        static let retreat = String(localized: "card_detail.layout.retreat")
        static let loadError = String(localized: "card_detail.layout.loadError")
        static let ownedLanguage = String(localized: "card_detail.owned_language")
        static let ownershipError = String(localized: "card_detail.ownership_error")
        static let loading = String(localized: "card_detail.layout.loading")
        static let title = String(localized: "card_detail.layout.title")
        static let language = String(localized: "card_detail.field.language")
        static let set = String(localized: "card_detail.field.set")
        static let number = String(localized: "card_detail.field.number")
        static let regulationMark = String(localized: "card_detail.field.regulation_mark")
        static let rarity = String(localized: "card_detail.field.rarity")
        static let foil = String(localized: "card_detail.field.foil")
        static let ruleMarks = String(localized: "card_detail.field.rule_marks")
        static let sourceTags = String(localized: "card_detail.field.source_tags")
        static let stage = String(localized: "card_detail.field.stage")
        static let subtype = String(localized: "card_detail.field.subtype")
        static let collection = String(localized: "card_detail.field.collection")
        static let text = String(localized: "card_detail.field.text")
        static let reminder = String(localized: "card_detail.field.reminder")
        static let ability = String(localized: "card_detail.field.ability")
        static let cardText = String(localized: "card_detail.field.card_text")
        static let noCardText = String(localized: "card_detail.field.no_card_text")
        static let rule = String(localized: "card_detail.field.rule")

        static let decksEmpty = String(localized: "card_detail.decks.empty")
        static let decksEquivalentPrinting = String(localized: "card_detail.decks.equivalent_printing")

        static func decksRequiredCopies(_ count: Int) -> String {
            String(format: String(localized: "card_detail.decks.required_copies"), count)
        }

        enum Section {
            static let decks = String(localized: "card_detail.tab.decks")
        }
    }
}
