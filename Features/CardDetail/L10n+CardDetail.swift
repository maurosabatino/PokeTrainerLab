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
        static let sectionPickerLabel = String(localized: "card_detail.section_picker_label")
        static let addToFavorites = String(localized: "card_detail.accessibility.add_favorites")
        static let removeFromFavorites = String(localized: "card_detail.accessibility.remove_favorites")
        static let openFullscreen = String(localized: "card_detail.accessibility.open_fullscreen")

        static let printings = String(localized: "card_detail.layout.printings")
        static let rules = String(localized: "card_detail.layout.rules")
        static let ownedCopies = String(localized: "card_detail.layout.ownedCopies")
        static let statistics = String(localized: "card_detail.layout.statistics")
        static let hp = String(localized: "card_detail.layout.hp")
        static let type = String(localized: "card_detail.layout.type")
        static let weakness = String(localized: "card_detail.layout.weakness")
        static let retreat = String(localized: "card_detail.layout.retreat")
        static let loadError = String(localized: "card_detail.layout.loadError")
        static let ownershipError = String(localized: "card_detail.ownership_error")
        static let loading = String(localized: "card_detail.layout.loading")
        static let title = String(localized: "card_detail.layout.title")

        static let decksEmpty = String(localized: "card_detail.decks.empty")
        static let decksEquivalentPrinting = String(localized: "card_detail.decks.equivalent_printing")

        static func decksRequiredCopies(_ count: Int) -> String {
            String(format: String(localized: "card_detail.decks.required_copies"), count)
        }

        enum Tab {
            static let info = String(localized: "card_detail.tab.info")
            static let variants = String(localized: "card_detail.tab.variants")
            static let decks = String(localized: "card_detail.tab.decks")
        }
    }
}
