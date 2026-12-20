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

    // Slice C: single flag selector defaults to the catalog language,
    // tracked languages stay visible, and ownership recorded on the
    // pre-fix `__holo` phantom merges into the canonical stamped
    // holo (summed per language, persisted, alias row deleted).
    func test_cardDetail_languageSelectorDefaultsAndLegacyHoloOwnershipMerges() async {
        let italian = CardLanguage(identifier: "it-IT")
        let canonical = PokemonCard(
            id: "30th-001_it-IT",
            identity: CardIdentity(
                variantID: "30th-001_it-IT", functionalCardID: "bulbasaur",
                deckLimitID: "bulbasaur", localizedNameKey: "bulbasaur",
                archetypeID: "bulbasaur"
            ),
            name: "Bulbasaur", cardType: .pokemon, language: italian,
            setCode: "30th", collectorNumber: CollectorNumber(
                full: "001", numerator: "001", denominator: "", numeric: 1
            ),
            foil: CardFoil(type: "holo+stamp-30th"),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil)
        )
        let ownershipRepository = RecordingOwnershipRepository(rows: [
            CardOwnership(
                variantID: "30th-001_it-IT",
                copiesByLanguage: [CardLanguage.english.identifier: 1]
            ),
            CardOwnership(
                variantID: "30th-001_it-IT__holo",
                copiesByLanguage: [italian.identifier: 2]
            ),
            CardOwnership(variantID: "30th-001_it-IT__normal+stamp-30th", copiesCount: 1)
        ])
        let model = CardDetailViewModel(
            cardID: canonical.id, cardLanguage: italian,
            variants: [canonical],
            cardRepository: SingleCardRepository(card: canonical),
            cardOwnershipRepository: ownershipRepository
        )
        await model.load()

        XCTAssertEqual(model.selectedOwnershipLanguage, italian)
        XCTAssertEqual(model.supportedOwnershipLanguages.first, italian)
        XCTAssertTrue(model.supportedOwnershipLanguages.contains(.japanese))
        // 2 IT (__holo) + 1 legacy unspecified (__normal+stamp) + 1 EN.
        XCTAssertEqual(model.copiesCount(for: canonical), 4)
        XCTAssertEqual(model.copiesCount(for: canonical, language: italian), 3)
        XCTAssertEqual(model.trackedLanguages(for: canonical), [italian, .english])
        let saved = await ownershipRepository.saved
        XCTAssertEqual(saved.map(\.variantID), ["30th-001_it-IT"])
        XCTAssertEqual(saved.first?.copiesCount, 4)
        let deleted = await ownershipRepository.deleted
        XCTAssertEqual(
            Set(deleted),
            ["30th-001_it-IT__holo", "30th-001_it-IT__normal+stamp-30th"]
        )

        model.selectOwnershipLanguage(.english)
        XCTAssertEqual(model.selectedOwnershipLanguage, .english)
        await model.incrementOwnership(for: canonical, language: .english)
        XCTAssertEqual(model.copiesCount(for: canonical, language: .english), 2)
        XCTAssertEqual(model.copiesCount(for: canonical, language: italian), 3)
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

private struct SingleCardRepository: CardRepository {
    let card: PokemonCard

    func cards() async throws -> [PokemonCard] { [card] }
    func cards(set _: CardSet) async throws -> [PokemonCard] { [card] }
    func card(id _: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard { card }
    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] { [card] }
    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] { [card] }
    func cards(
        setAbbreviation _: String, collectorNumber _: String, language _: CardLanguage
    ) async throws -> [PokemonCard] { [card] }
}

private actor RecordingOwnershipRepository: CardOwnershipRepository {
    private var rows: [String: CardOwnership]
    private(set) var saved: [CardOwnership] = []
    private(set) var deleted: [String] = []

    init(rows: [CardOwnership]) {
        self.rows = Dictionary(uniqueKeysWithValues: rows.map { ($0.variantID, $0) })
    }

    func ownerships() async throws -> [CardOwnership] { Array(rows.values) }

    func ownerships(for variantIDs: Set<String>) async throws -> [CardOwnership] {
        rows.values.filter { variantIDs.contains($0.variantID) }
    }

    func ownership(for variantID: String) async throws -> CardOwnership? { rows[variantID] }

    func save(_ ownership: CardOwnership) async throws {
        rows[ownership.variantID] = ownership
        saved.append(ownership)
    }

    func deleteOwnership(for variantID: String) async throws {
        rows.removeValue(forKey: variantID)
        deleted.append(variantID)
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
