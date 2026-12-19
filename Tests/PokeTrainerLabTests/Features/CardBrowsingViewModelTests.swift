import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

@MainActor
final class CardBrowsingViewModelTests: XCTestCase {
    func test_searchUpdatesResultsAndClearsWhenQueryIsRemoved() async {
        let model = SearchViewModel(cardRepository: BrowsingCardRepository())
        await model.load()
        XCTAssertTrue(model.results.isEmpty)
        model.searchText = "pineco"
        await model.updateResults(debounce: false)
        XCTAssertEqual(model.results.map(\.name), ["Pineco"])
        model.searchText = ""
        await model.updateResults(debounce: false)
        XCTAssertTrue(model.results.isEmpty)
    }

    func test_searchCombinesQueryAndCardTypeFilter() async {
        let model = SearchViewModel(cardRepository: BrowsingCardRepository())
        await model.load()
        model.searchText = "PINECO"
        model.selectedCardType = .trainer
        await model.updateResults(debounce: false)
        XCTAssertTrue(model.results.isEmpty)
        model.resetFilters()
        await model.updateResults(debounce: false)
        XCTAssertEqual(model.results.count, 1)
    }

    func test_searchFormatFilter_defaultsToAllAndResetRestoresIt() async {
        // The Scarlet & Violet set code establishes Expanded legality
        // even though the fixture has no regulation mark for Standard.
        let model = SearchViewModel(cardRepository: BrowsingCardRepository())
        await model.load()
        XCTAssertEqual(model.selectedFormatFilter, .all)
        XCTAssertFalse(model.hasActiveFilters)
        model.searchText = "pineco"
        await model.updateResults(debounce: false)
        XCTAssertEqual(model.results.map(\.name), ["Pineco"])

        model.selectFormatFilter(.standard)
        XCTAssertTrue(model.hasActiveFilters)
        XCTAssertEqual(model.activeFiltersCount, 1)
        await model.updateResults(debounce: false)
        XCTAssertTrue(model.results.isEmpty)

        model.selectFormatFilter(.expanded)
        await model.updateResults(debounce: false)
        XCTAssertEqual(model.results.map(\.name), ["Pineco"])

        model.resetFilters()
        XCTAssertEqual(model.selectedFormatFilter, .all)
        XCTAssertFalse(model.hasActiveFilters)
        await model.updateResults(debounce: false)
        XCTAssertEqual(model.results.map(\.name), ["Pineco"])
    }

    func test_pricingFailureKeepsCardAndCachedPricesVisible() async {
        let repository = BrowsingCardRepository()
        let model = CardDetailViewModel(
            cardID: repository.sample.id, cardLanguage: repository.sample.language,
            cardRepository: repository
        )
        await model.load()
        await model.loadPricing(using: OfflinePricingProvider())
        XCTAssertEqual(model.card?.name, "Pineco")
        XCTAssertEqual(model.pricing?.entries.first?.low, 0.02)
        XCTAssertNotNil(model.pricingErrorMessage)
        XCTAssertNil(model.errorMessage)
        XCTAssertFalse(model.isLoadingPricing)
    }
}

private struct BrowsingCardRepository: CardRepository {
    let sample = PokemonCard(
        id: "sv01-001_en-US",
        identity: CardIdentity(
            variantID: "sv01-001_en-US", functionalCardID: "pineco", deckLimitID: "pineco",
            localizedNameKey: "pineco", archetypeID: "pineco"
        ),
        name: "Pineco", cardType: .pokemon, language: .english, setCode: "sv01",
        collectorNumber: CollectorNumber(full: "001", numerator: "001", denominator: "", numeric: 1),
        sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil)
    )

    func cards() async throws -> [PokemonCard] {
        [sample]
    }

    func cards(set _: CardSet) async throws -> [PokemonCard] {
        [sample]
    }

    func card(id _: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard {
        sample
    }

    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        [sample]
    }

    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        [sample]
    }

    func cards(setAbbreviation _: String, collectorNumber _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        [sample]
    }
}

private struct OfflinePricingProvider: CardPricingProvider {
    func cachedPricing(cardID: String, language: CardLanguage) async throws -> CardPricing? {
        CardPricing(
            variantID: "\(cardID)_\(language.identifier)", language: language, sourceProvider: .tcgDex,
            entries: [CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 0.02)]
        )
    }

    func refreshPricing(cardID _: String, language _: CardLanguage) async throws -> CardPricing? {
        throw URLError(.notConnectedToInternet)
    }
}
