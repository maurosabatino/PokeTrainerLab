import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

/// Watch-card data path: batch summary lookup for artwork/detail,
/// first-load state, and the zero-price guard at the view-model
/// boundary. Typed stub repositories, no network, no notifications.
@MainActor
@Suite(.serialized)
final class PriceWatchViewModelTests {
    private struct WatchStub: PriceWatchRepository {
        let items: [PriceWatchItem]
        func watchItems() async throws -> [PriceWatchItem] { items }
        func save(_: PriceWatchItem) async throws {}
        func deleteWatchItem(variantID _: String) async throws {}
    }

    private struct CardStub: CardRepository {
        let stored: [PokemonCard]

        func cards() async throws -> [PokemonCard] { stored }
        func cards(set _: CardSet) async throws -> [PokemonCard] { stored }
        func card(
            id _: PokemonCard.ID, language _: CardLanguage
        ) async throws -> PokemonCard { stored[0] }
        func cards(
            matchingDeckLimitID _: String, language _: CardLanguage
        ) async throws -> [PokemonCard] { stored }
        func cards(
            matchingName _: String, language _: CardLanguage
        ) async throws -> [PokemonCard] { stored }
        func cards(
            setAbbreviation _: String, collectorNumber _: String,
            language _: CardLanguage
        ) async throws -> [PokemonCard] { stored }
    }

    private struct PricingStub: CardPricingProvider {
        let pricing: CardPricing?

        func cachedPricing(
            cardID _: String, language _: CardLanguage
        ) async throws -> CardPricing? { pricing }
        func refreshPricing(
            cardID _: String, language _: CardLanguage
        ) async throws -> CardPricing? { pricing }
    }

    private func watchItem(language: CardLanguage = .appDefault) -> PriceWatchItem {
        PriceWatchItem(
            variantID: "30c-154", cardName: "Gengar ex", setCode: "30c",
            collectorNumber: "154", language: language,
            hasStoredPricingSource: true, thresholdEUR: 46
        )
    }

    private func card(language: CardLanguage) -> PokemonCard {
        PokemonCard(
            id: "30c-154",
            identity: CardIdentity(
                variantID: "30c-154", functionalCardID: "gengar-ex",
                deckLimitID: "gengar-ex", localizedNameKey: "gengar-ex"
            ),
            name: "Gengar ex", cardType: .pokemon, language: language,
            setCode: "30c", setAbbreviation: "30C",
            collectorNumber: CollectorNumber(
                full: "154/198", numerator: "154", denominator: "198",
                numeric: 154
            ),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: URL(string: "https://example.com/g.png")),
            pokemonDetails: PokemonDetails(
                stage: "Stage 2", hp: 310, retreatCost: 1, dexIDs: [94]
            )
        )
    }

    private func pricing(low: Double) -> CardPricing {
        CardPricing(
            variantID: "30c-154", language: .appDefault,
            sourceProvider: .tcgDex,
            entries: [CardPriceEntry(
                market: .cardmarket, currencyCode: "EUR", low: low
            )]
        )
    }

    @Test
    func testLoadMatchesSummaryOnExactLanguageAndEndsLoading() async {
        let item = watchItem()
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            cardRepository: CardStub(stored: [
                card(language: .english),
                card(language: .appDefault)
            ])
        )
        #expect(viewModel.isLoading)
        await viewModel.load()
        #expect(!(viewModel.isLoading))
        #expect((viewModel.summary(for: item)?.language) == .appDefault)
        #expect((viewModel.summary(for: item)?.images.front?.absoluteString) == "https://example.com/g.png")
        #expect((viewModel.cardTraderState(for: item)) == .notChecked)
    }

    @Test
    func testLoadWithoutExactLanguageSummaryKeepsPlaceholderPath() async {
        let item = watchItem()
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            cardRepository: CardStub(stored: [card(language: .english)])
        )
        await viewModel.load()
        #expect((viewModel.summary(for: item)) == nil)
        #expect((viewModel.items) == [item])
    }

    @Test
    func testZeroCachedPriceIsNoPriceAndNeverBelowThreshold() async {
        let item = watchItem()
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            pricingProvider: PricingStub(pricing: pricing(low: 0))
        )
        await viewModel.load()
        #expect((viewModel.cachedPriceEUR(for: item)) == nil)
        #expect(!(viewModel.isBelowThreshold(item)))
    }

    @Test
    func testRealCachedPriceBelowThresholdStillAlerts() async {
        let item = watchItem()
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            pricingProvider: PricingStub(pricing: pricing(low: 44.10))
        )
        await viewModel.load()
        #expect((viewModel.cachedPriceEUR(for: item)) == 44.10)
        #expect(viewModel.isBelowThreshold(item))
    }

    // Marketplace preferences: Cardmarket disabled for the watch's
    // catalog hides the cached price and the below-threshold state;
    // re-enabling (live update from Settings) restores both from the
    // stored cache without a reload.
    @Test
    func testCardmarketDisabledHidesCachedPriceUntilReenabled() async {
        let item = watchItem()
        var preferences = MarketplacePreferences.default
        preferences.setEnabled(false, for: .cardmarket, in: .international)
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            pricingProvider: PricingStub(pricing: pricing(low: 44.10)),
            marketplacePreferences: preferences
        )
        await viewModel.load()
        #expect((viewModel.cachedPriceEUR(for: item)) == nil)
        #expect(!(viewModel.isBelowThreshold(item)))
        #expect(!(viewModel.selection(for: item).isCardmarketEnabled))
        #expect(viewModel.selection(for: item).isCardTraderEnabled)

        viewModel.updateMarketplacePreferences(.default)
        #expect((viewModel.cachedPriceEUR(for: item)) == 44.10)
        #expect(viewModel.isBelowThreshold(item))
    }

    @Test
    func testJapaneseWatchUsesJapaneseCatalogSelection() async {
        let item = watchItem(language: .japanese)
        var preferences = MarketplacePreferences.default
        preferences.setEnabled(false, for: .cardmarket, in: .international)
        preferences.setEnabled(false, for: .cardTrader, in: .japanese)
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            marketplacePreferences: preferences
        )
        await viewModel.load()
        #expect(viewModel.isEnabled(.cardmarket, for: item))
        #expect(!(viewModel.isEnabled(.cardTrader, for: item)))
        #expect((viewModel.cardTraderState(for: item)) == .notChecked)
        #expect(!(viewModel.cardTraderNeedsConfirmation(item)))
    }

    @Test
    func testRemoveClearsCardData() async {
        let item = watchItem()
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            cardRepository: CardStub(stored: [card(language: .appDefault)]),
            pricingProvider: PricingStub(pricing: pricing(low: 44.10))
        )
        await viewModel.load()
        #expect((viewModel.summary(for: item)) != nil)
        await viewModel.remove(item)
        #expect(viewModel.items.isEmpty)
        #expect((viewModel.summary(for: item)) == nil)
        #expect((viewModel.cachedPriceEUR(for: item)) == nil)
    }
}
