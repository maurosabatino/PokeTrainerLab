import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLab

@MainActor
@Suite(.serialized)
final class CardBrowsingViewModelTests {
    @Test
    func test_searchUpdatesResultsAndClearsWhenQueryIsRemoved() async {
        let model = SearchViewModel(cardRepository: BrowsingCardRepository())
        await model.load()
        #expect(model.results.isEmpty)
        model.searchText = "pineco"
        await model.updateResults(debounce: false)
        #expect((model.results.map(\.name)) == ["Pineco"])
        model.searchText = ""
        await model.updateResults(debounce: false)
        #expect(model.results.isEmpty)
    }

    @Test
    func test_searchCombinesQueryAndCardTypeFilter() async {
        let model = SearchViewModel(cardRepository: BrowsingCardRepository())
        await model.load()
        model.searchText = "PINECO"
        model.selectedCardType = .trainer
        await model.updateResults(debounce: false)
        #expect(model.results.isEmpty)
        model.resetFilters()
        await model.updateResults(debounce: false)
        #expect((model.results.count) == 1)
    }

    @Test
    func test_searchFormatFilter_defaultsToAllAndResetRestoresIt() async {
        // The Scarlet & Violet set code establishes Expanded legality
        // even though the fixture has no regulation mark for Standard.
        let model = SearchViewModel(cardRepository: BrowsingCardRepository())
        await model.load()
        #expect((model.selectedFormatFilter) == .all)
        #expect(!(model.hasActiveFilters))
        model.searchText = "pineco"
        await model.updateResults(debounce: false)
        #expect((model.results.map(\.name)) == ["Pineco"])

        model.selectFormatFilter(.standard)
        #expect(model.hasActiveFilters)
        #expect((model.activeFiltersCount) == 1)
        await model.updateResults(debounce: false)
        #expect(model.results.isEmpty)

        model.selectFormatFilter(.expanded)
        await model.updateResults(debounce: false)
        #expect((model.results.map(\.name)) == ["Pineco"])

        model.resetFilters()
        #expect((model.selectedFormatFilter) == .all)
        #expect(!(model.hasActiveFilters))
        await model.updateResults(debounce: false)
        #expect((model.results.map(\.name)) == ["Pineco"])
    }

    // Slice C: single flag selector defaults to the catalog language,
    // tracked languages stay visible, and ownership recorded on the
    // pre-fix `__holo` phantom merges into the canonical stamped
    // holo (summed per language, persisted, alias row deleted).
    @Test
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

        #expect((model.selectedOwnershipLanguage) == italian)
        #expect((model.supportedOwnershipLanguages.first) == italian)
        #expect(model.supportedOwnershipLanguages.contains(.japanese))
        // 2 IT (__holo) + 1 legacy unspecified (__normal+stamp) + 1 EN.
        #expect((model.copiesCount(for: canonical)) == 4)
        #expect((model.copiesCount(for: canonical, language: italian)) == 3)
        #expect((model.trackedLanguages(for: canonical)) == [italian, .english])
        let saved = await ownershipRepository.saved
        #expect((saved.map(\.variantID)) == ["30th-001_it-IT"])
        #expect((saved.first?.copiesCount) == 4)
        let deleted = await ownershipRepository.deleted
        #expect(Set(deleted) == ["30th-001_it-IT__holo", "30th-001_it-IT__normal+stamp-30th"])

        model.selectOwnershipLanguage(.english)
        #expect((model.selectedOwnershipLanguage) == .english)
        await model.incrementOwnership(for: canonical, language: .english)
        #expect((model.copiesCount(for: canonical, language: .english)) == 2)
        #expect((model.copiesCount(for: canonical, language: italian)) == 3)
    }

    @Test
    func test_pricingFailureKeepsCardAndCachedPricesVisible() async {
        let repository = BrowsingCardRepository()
        let model = CardDetailViewModel(
            cardID: repository.sample.id, cardLanguage: repository.sample.language,
            cardRepository: repository
        )
        await model.load()
        await model.loadPricing(using: OfflinePricingProvider())
        #expect((model.card?.name) == "Pineco")
        #expect((model.pricing?.entries.first?.low) == 0.02)
        #expect((model.pricingErrorMessage) != nil)
        #expect((model.errorMessage) == nil)
        #expect(!(model.isLoadingPricing))
    }

    @Test
    func test_fullscreenIndexStepsOnlyWithinSelectedPrinting() {
        let first = LensCardRepository.printing(138)
        let other = LensCardRepository.printing(141)
        let reverse = LensCardRepository.printing(138, finish: "reverse")
        let index = CardFullscreenPrintingIndex(options: [first, other, reverse].map {
            CardFullscreenVariantOption(card: $0, title: $0.id)
        })
        #expect(index.groups.count == 2)
        #expect(index.variantIndices(at: 0) == [0, 2])
        #expect(index.nextVariantIndex(after: 0, by: 1) == 2)
        #expect(index.nextVariantIndex(after: 2, by: 1) == 0)
        #expect(index.nextVariantIndex(after: 1, by: 1) == nil)
        #expect(index.index(for: index.identity(at: 0), preferred: 2) == 2)
        #expect(index.index(for: index.identity(at: 0), preferred: 1) == 0)
    }

    @Test
    func test_reprintSwitchRestoresItsVariantAndKeepsOwnershipScoped() async throws {
        let first = LensCardRepository.printing(138)
        let reverse = LensCardRepository.printing(138, finish: "reverse")
        let second = LensCardRepository.printing(141)
        let model = CardDetailViewModel(
            cardID: first.id, cardLanguage: .appDefault,
            cardRepository: LensCardRepository(printings: [first, reverse, second]),
            cardOwnershipRepository: RecordingOwnershipRepository(rows: [
                CardOwnership(variantID: first.identity.variantID, copiesByLanguage: [CardLanguage.appDefault.identifier: 1]),
                CardOwnership(variantID: reverse.identity.variantID, copiesByLanguage: [CardLanguage.appDefault.identifier: 3])
            ])
        )
        await model.load()
        #expect(model.printingGroups.count == 2)
        #expect(Set(model.variants.map(\.id)) == [first.id, reverse.id])
        model.selectPrinting(reverse)
        let otherGroup = try #require(model.printingGroups.first { $0.representativeCard.id == second.id })
        model.selectReprint(otherGroup)
        #expect(model.variants.map(\.id) == [second.id])
        let firstGroup = try #require(model.printingGroups.first { $0.representativeCard.id == first.id })
        model.selectReprint(firstGroup)
        #expect(model.card?.id == reverse.id)
        #expect(model.copiesCount(for: first) == 1)
        #expect(model.copiesCount(for: reverse) == 3)
        #expect(model.copiesCount(for: second) == 0)
    }

    @Test
    func test_refreshAfterRelatedPushPreservesSelectedFinishAndRefreshesCopies() async throws {
        let regular = LensCardRepository.printing(138)
        let reverse = LensCardRepository.printing(138, finish: "reverse")
        let repository = RecordingOwnershipRepository(rows: [
            CardOwnership(variantID: reverse.id, copiesByLanguage: [CardLanguage.appDefault.identifier: 1])
        ])
        let model = CardDetailViewModel(
            cardID: regular.id, cardLanguage: .appDefault,
            cardRepository: LensCardRepository(printings: [regular, reverse]), cardOwnershipRepository: repository
        )
        await model.load()
        model.selectPrinting(reverse)
        try await repository.save(CardOwnership(variantID: reverse.id, copiesByLanguage: [CardLanguage.appDefault.identifier: 4]))
        await model.refreshVisibleOwnership()
        #expect(model.card?.id == reverse.id)
        #expect(model.copiesCount(for: reverse) == 4)
        #expect(model.copiesCount(for: regular) == 0)
        #expect(Set(model.variants.map(\.id)) == [regular.id, reverse.id])
    }

    @Test
    func test_lensSwitchKeepsCopiesScopedAndIgnoresLateQuote() async {
        let first = LensCardRepository.printing(138)
        let second = LensCardRepository.printing(141)
        let model = CardDetailViewModel(
            cardID: first.id, cardLanguage: .appDefault,
            cardRepository: LensCardRepository(printings: [first, second]),
            cardOwnershipRepository: RecordingOwnershipRepository(rows: [
                CardOwnership(variantID: first.identity.variantID, copiesByLanguage: [CardLanguage.appDefault.identifier: 1]),
                CardOwnership(variantID: second.identity.variantID, copiesByLanguage: [CardLanguage.english.identifier: 2])
            ])
        )
        await model.load()
        #expect((model.lensPrintings.map(\.id)) == [first.id, second.id])
        #expect(model.printingGroups.count == 2)
        #expect(model.selectedPrintingGroup?.representativeCard.id == first.id)
        let provider = LensPricingProvider()
        let oldLoad = Task { await model.loadPricing(using: provider) }
        await provider.waitForFirstRefresh()

        if let group = model.printingGroups.last {
            model.selectReprint(group)
        }
        #expect((model.card?.id) == (second.id))
        #expect(model.selectedPrintingGroup?.representativeCard.id == second.id)
        #expect((model.variants.map(\.id)) == [second.id])
        #expect((model.pricing) == nil)
        #expect((model.copiesCount(for: second, language: .appDefault)) == 0)
        #expect((model.copiesCount(for: second, language: .english)) == 2)
        await model.loadPricing(using: provider)
        await provider.finishFirstRefresh()
        await oldLoad.value
        #expect((model.card?.id) == (second.id))
        #expect((model.pricing?.variantID) == (second.identity.variantID))
        #expect(!(model.isLoadingPricing))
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

private struct LensCardRepository: CardRepository {
    let printings: [PokemonCard]

    static func printing(_ number: Int, finish: String? = nil) -> PokemonCard {
        let id = "me06-\(number)_\(CardLanguage.appDefault.identifier)" + (finish.map { "__" + $0 } ?? "")
        return PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: "mega-rayquaza-ex", deckLimitID: "mega-rayquaza-ex",
                localizedNameKey: "mega-rayquaza-ex", archetypeID: "rayquaza"
            ),
            name: "Mega Rayquaza-ex", cardType: .pokemon, language: .appDefault, setCode: "me06",
            collectorNumber: CollectorNumber(
                full: "\(number)/103", numerator: String(number), denominator: "103", numeric: number
            ),
            foil: finish.map { CardFoil(type: $0) },
            sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil)
        )
    }

    func cards() async throws -> [PokemonCard] { printings }
    func cards(set _: CardSet) async throws -> [PokemonCard] { printings }
    func card(id: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard {
        try #require(printings.first { $0.id == id })
    }
    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        printings
    }
    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] { printings }
    func cards(
        setAbbreviation _: String, collectorNumber: String, language _: CardLanguage
    ) async throws -> [PokemonCard] {
        printings.filter { $0.collectorNumber.numerator == collectorNumber }
    }
}

private actor LensPricingProvider: CardPricingProvider {
    private var firstRefresh: CheckedContinuation<Void, Never>?
    private var startWaiter: CheckedContinuation<Void, Never>?

    func cachedPricing(cardID _: String, language _: CardLanguage) async throws -> CardPricing? { nil }

    func refreshPricing(cardID: String, language: CardLanguage) async throws -> CardPricing? {
        if cardID == "me06-138" {
            await withCheckedContinuation { continuation in
                firstRefresh = continuation
                startWaiter?.resume()
                startWaiter = nil
            }
        }
        return CardPricing(
            variantID: "\(cardID)_\(language.identifier)", language: language, sourceProvider: .tcgDex,
            entries: [CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 0.02)]
        )
    }

    func waitForFirstRefresh() async {
        guard firstRefresh == nil else { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func finishFirstRefresh() {
        firstRefresh?.resume()
        firstRefresh = nil
    }
}
