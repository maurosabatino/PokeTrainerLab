extension L10n {
    enum CardDetail {
        static let average30 = String(localized: "card_detail.pricing.average30")
        static let average7 = String(localized: "card_detail.pricing.average7")
        static let averagePrice = String(localized: "card_detail.pricing.averagePrice")
        static let lowPrice = String(localized: "card_detail.pricing.lowPrice")
        static let marketPrice = String(localized: "card_detail.pricing.marketPrice")
        static let pricingError = String(localized: "card_detail.pricing.pricingError")
        static let noPrices = String(localized: "card_detail.pricing.noPrices")
        static let cardmarketIdentityUnverified = String(localized: "card_detail.pricing.cardmarketIdentityUnverified")
        static let pricingScope = String(localized: "card_detail.pricing.pricingScope")
        static let refreshPrices = String(localized: "card_detail.pricing.refreshPrices")
        static let pricesTitle = String(localized: "card_detail.pricing.pricesTitle")
        static let bestPrice = String(localized: "card_detail.pricing.hero.bestPrice")
        static let bestBadge = String(localized: "card_detail.pricing.hero.bestBadge")
        static let noPriceHint = String(localized: "card_detail.pricing.hero.noPriceHint")
        static let pricesLoading = String(localized: "card_detail.pricing.hero.loading")
        static let cacheLabel = String(localized: "card_detail.pricing.hero.cache")
        static let sourceLoading = String(localized: "card_detail.pricing.hero.sourceLoading")
        static let sourceInactive = String(localized: "card_detail.pricing.hero.sourceInactive")
        static let sourceNoOffers = String(localized: "card_detail.pricing.hero.sourceNoOffers")
        static let sourceNotFound = String(localized: "card_detail.pricing.hero.sourceNotFound")
        static let sourceNeedsConfirmation = String(
            localized: "card_detail.pricing.hero.sourceNeedsConfirmation"
        )
        static let sourceUnavailable = String(
            localized: "card_detail.pricing.hero.sourceUnavailable"
        )
        static let historyNone = String(localized: "card_detail.pricing.hero.historyNone")
        static let historyChartLabel = String(
            localized: "card_detail.pricing.hero.historyChartLabel"
        )
        static let watchThresholdTitle = String(
            localized: "card_detail.pricing.hero.watchThresholdTitle"
        )
        static let openInBrowser = String(
            localized: "card_detail.pricing.marketplace.openInBrowser"
        )
        static let openInApp = String(
            localized: "card_detail.pricing.marketplace.openInApp"
        )
        static let marketplacesDisabledHint = String(
            localized: "card_detail.pricing.marketplace.allDisabledHint"
        )

        static func openOnMarketplace(_ marketplace: String) -> String {
            String(format: String(localized: "card_detail.pricing.marketplace.openOn"), marketplace)
        }

        static func searchOnMarketplace(_ marketplace: String) -> String {
            String(
                format: String(
                    localized: "card_detail.pricing.marketplace.searchOn"
                ),
                marketplace
            )
        }

        static func cacheAt(_ date: String) -> String {
            String(format: String(localized: "card_detail.pricing.hero.cacheAt"), date)
        }

        static func vsBest(_ delta: String) -> String {
            String(format: String(localized: "card_detail.pricing.hero.vsBest"), delta)
        }

        static func historyPoints(_ count: Int) -> String {
            String(format: String(localized: "card_detail.pricing.hero.historyPoints"), count)
        }

        static func historySinglePoint(_ date: String) -> String {
            String(
                format: String(localized: "card_detail.pricing.hero.historySinglePoint"),
                date
            )
        }

        static func historyChange(amount: String, percent: String, date: String) -> String {
            String(
                format: String(localized: "card_detail.pricing.hero.historyChange"),
                amount, percent, date
            )
        }
        static let trainerDetailsTitle = String(localized: "card_detail.trainer_details_title")
        static let pokemonDetailsTitle = String(localized: "card_detail.pokemon_details_title")
        static let metadataTitle = String(localized: "card_detail.metadata_title")
        static let addToFavorites = String(localized: "card_detail.accessibility.add_favorites")
        static let removeFromFavorites = String(localized: "card_detail.accessibility.remove_favorites")
        static let openFullscreen = String(localized: "card_detail.accessibility.open_fullscreen")

        static let fullscreenZoomIn = String(localized: "card_detail.fullscreen.zoom_in")
        static let fullscreenZoomOut = String(localized: "card_detail.fullscreen.zoom_out")
        static let nextCard = String(localized: "card_detail.browse.next_card")
        static let previousCard = String(localized: "card_detail.browse.previous_card")
        static let fullscreenNextVariant = String(localized: "card_detail.fullscreen.next_variant")
        static let fullscreenPreviousVariant = String(localized: "card_detail.fullscreen.previous_variant")
        static let fullscreenVariants = String(localized: "card_detail.fullscreen.variants")
        static let fullscreenFlip = String(localized: "card_detail.fullscreen.flip")
        static let fullscreenBack = String(localized: "card_detail.fullscreen.back")
        static let fullscreenHint = String(localized: "card_detail.fullscreen.hint")

        static func fullscreenZoomValue(_ percent: Int) -> String {
            String(format: String(localized: "card_detail.fullscreen.zoom_value"), percent)
        }

        static let lensCompare = String(localized: "card_detail.lens.compare")
        static let lensIllustrator = String(localized: "card_detail.lens.illustrator")
        static let lensMarket = String(localized: "card_detail.lens.market")
        static let lensOpenPrinting = String(localized: "card_detail.lens.open_printing")
        static let lensPlay = String(localized: "card_detail.lens.play")
        static let lensSheet = String(localized: "card_detail.lens.sheet")

        static let printings = String(localized: "card_detail.layout.printings")
        static let reprints = String(localized: "card_detail.layout.reprints")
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
