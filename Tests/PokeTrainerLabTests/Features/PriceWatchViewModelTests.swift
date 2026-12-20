import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

/// Watch-card data path: batch summary lookup for artwork/detail,
/// first-load state, and the zero-price guard at the view-model
/// boundary. Typed stub repositories, no network, no notifications.
@MainActor
final class PriceWatchViewModelTests: XCTestCase {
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

    func testLoadMatchesSummaryOnExactLanguageAndEndsLoading() async {
        let item = watchItem()
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            cardRepository: CardStub(stored: [
                card(language: .english),
                card(language: .appDefault)
            ])
        )
        XCTAssertTrue(viewModel.isLoading)
        await viewModel.load()
        XCTAssertFalse(viewModel.isLoading)
        XCTAssertEqual(viewModel.summary(for: item)?.language, .appDefault)
        XCTAssertEqual(
            viewModel.summary(for: item)?.images.front?.absoluteString,
            "https://example.com/g.png"
        )
        XCTAssertEqual(viewModel.cardTraderState(for: item), .notChecked)
    }

    func testLoadWithoutExactLanguageSummaryKeepsPlaceholderPath() async {
        let item = watchItem()
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            cardRepository: CardStub(stored: [card(language: .english)])
        )
        await viewModel.load()
        XCTAssertNil(viewModel.summary(for: item))
        XCTAssertEqual(viewModel.items, [item])
    }

    func testZeroCachedPriceIsNoPriceAndNeverBelowThreshold() async {
        let item = watchItem()
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            pricingProvider: PricingStub(pricing: pricing(low: 0))
        )
        await viewModel.load()
        XCTAssertNil(viewModel.cachedPriceEUR(for: item))
        XCTAssertFalse(viewModel.isBelowThreshold(item))
    }

    func testRealCachedPriceBelowThresholdStillAlerts() async {
        let item = watchItem()
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            pricingProvider: PricingStub(pricing: pricing(low: 44.10))
        )
        await viewModel.load()
        XCTAssertEqual(viewModel.cachedPriceEUR(for: item), 44.10)
        XCTAssertTrue(viewModel.isBelowThreshold(item))
    }

    // Marketplace preferences: Cardmarket disabled for the watch's
    // catalog hides the cached price and the below-threshold state;
    // re-enabling (live update from Settings) restores both from the
    // stored cache without a reload.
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
        XCTAssertNil(viewModel.cachedPriceEUR(for: item))
        XCTAssertFalse(viewModel.isBelowThreshold(item))
        XCTAssertFalse(viewModel.selection(for: item).isCardmarketEnabled)
        XCTAssertTrue(viewModel.selection(for: item).isCardTraderEnabled)

        viewModel.updateMarketplacePreferences(.default)
        XCTAssertEqual(viewModel.cachedPriceEUR(for: item), 44.10)
        XCTAssertTrue(viewModel.isBelowThreshold(item))
    }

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
        XCTAssertTrue(viewModel.isEnabled(.cardmarket, for: item))
        XCTAssertFalse(viewModel.isEnabled(.cardTrader, for: item))
        XCTAssertEqual(viewModel.cardTraderState(for: item), .notChecked)
        XCTAssertFalse(viewModel.cardTraderNeedsConfirmation(item))
    }

    func testRemoveClearsCardData() async {
        let item = watchItem()
        let viewModel = PriceWatchViewModel(
            repository: WatchStub(items: [item]),
            cardRepository: CardStub(stored: [card(language: .appDefault)]),
            pricingProvider: PricingStub(pricing: pricing(low: 44.10))
        )
        await viewModel.load()
        XCTAssertNotNil(viewModel.summary(for: item))
        await viewModel.remove(item)
        XCTAssertTrue(viewModel.items.isEmpty)
        XCTAssertNil(viewModel.summary(for: item))
        XCTAssertNil(viewModel.cachedPriceEUR(for: item))
    }
}
