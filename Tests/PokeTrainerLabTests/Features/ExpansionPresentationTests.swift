import Foundation
import PokeTrainerLabDomain
import PokeTrainerLabData
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class ExpansionPresentationTests {
    @Test
    func testIndependentGridAndListPreferencesPerSetAndLanguage() throws {
        let suite = "ExpansionPresentationTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ExpansionPresentationStore(defaults: defaults)
        let first = fixture("30th", language: .appDefault)
        let other = fixture("me06", language: .appDefault)
        let english = fixture("30th", language: .english)

        var saved = store.load(set: first)
        saved.layout = .binder
        saved.grid.columns = 4
        saved.grid.showName = true
        saved.grid.showNumber = false
        saved.list.showName = false
        saved.list.quickEdit = true
        saved.binder.pocketsPerPage = 12
        store.save(saved, set: first)
        store.savePage(7, set: first)

        #expect((store.load(set: first)) == saved)
        #expect((store.page(set: first)) == 7)
        for set in [other, english] {
            #expect((store.load(set: set)) == ExpansionPresentation())
            #expect((store.page(set: set)) == 0)
        }
    }

    @Test
    func testSharedBrowserMigratesLayoutAndPersistsDifferentScopes() throws {
        let suite = "CardBrowserPreferences.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("list", forKey: "ptl.layout.search")
        let store = ExpansionPresentationStore(defaults: defaults)
        var saved = store.load(scope: "search")
        #expect(saved.layout == .list)
        #expect(saved.grid.showSetCode)
        saved.layout = .binder
        saved.grid.columns = 4
        saved.grid.priceVisible = true
        store.save(saved, scope: "search")
        store.savePage(3, scope: "search.ak ira")
        #expect(store.load(scope: "search") == saved)
        #expect(store.page(scope: "search.ak ira") == 3)
        #expect(store.load(scope: "pokedexLinkedCards").layout == .grid)
        #expect(store.load(scope: "myCollection", ownedCollection: true).grid.priceVisible)
    }

    @Test
    func testGrayscaleDefaultsAndIndependentLayoutPreferences() throws {
        // Pre-feature JSON contains no grayscale preference; saved layout and
        // column settings must survive decoding intact.
        var legacy = ExpansionPresentation()
        legacy.grid.columns = 4
        let data = try JSONEncoder().encode(legacy)
        var restored = try JSONDecoder().decode(ExpansionPresentation.self, from: data)
        #expect(restored.grid.columns == 4)
        #expect(!restored.graysMissingArtwork)
        restored.graysMissingArtwork = true
        restored.layout = .list
        #expect(!restored.graysMissingArtwork)
        restored.graysMissingArtwork = true
        restored.layout = .binder
        #expect(restored.graysMissingArtwork)
        restored.graysMissingArtwork = false
        restored.layout = .grid
        #expect(restored.graysMissingArtwork)
        let saved = try JSONDecoder().decode(ExpansionPresentation.self, from: JSONEncoder().encode(restored))
        #expect(saved == restored)
        #expect(saved.binder.grayMissingArtwork == false)
    }

    @Test(arguments: [true, false])
    func testGrayscaleOnlyForKnownMissingArtwork(enabled: Bool) {
        #expect(!ExpansionPresentation.desaturatesArtwork(enabled: enabled, isOwned: nil))
        #expect(!ExpansionPresentation.desaturatesArtwork(enabled: enabled, isOwned: true))
        #expect(ExpansionPresentation.desaturatesArtwork(enabled: enabled, isOwned: false) == enabled)
    }

    @Test
    func testGridPricePreferenceIsOptInAndPreservesLegacyLayout() throws {
        var saved = ExpansionPresentation()
        saved.grid.columns = 4
        var decoded = try JSONDecoder().decode(ExpansionPresentation.self, from: JSONEncoder().encode(saved))
        #expect(!decoded.grid.priceVisible)
        #expect(decoded.grid.columns == 4)
        decoded.grid.priceVisible = true
        #expect(!decoded.list.showPrice)
        #expect(try JSONDecoder().decode(ExpansionPresentation.self, from: JSONEncoder().encode(decoded)).grid.priceVisible)
    }

    @Test
    func testCachedPricesDoNotLeakAcrossFinishesAndLanguages() {
        let base = priceFixture(suffix: "")
        let reverse = priceFixture(suffix: "__reverse")
        let grouped = BuildCollectionSlotsUseCase().execute(cards: [base, reverse])
        let ids = ExpansionCachedPriceLookup.ids(for: grouped, preferences: .default)
        #expect(ids == [base.id])
        let separated = CardCollectionSlot(
            identity: .init(setCode: reverse.setCode, collectorNumber: "003", functionalCardID: reverse.id),
            representativeCard: reverse, variants: [reverse]
        )
        #expect(ExpansionCachedPriceLookup.ids(for: [separated], preferences: .default).isEmpty)
        let records = [
            CardPricing(variantID: base.id, language: .italian, sourceProvider: .tcgDex, entries: [
                .init(market: .cardmarket, currencyCode: "EUR", low: 2.50),
                .init(market: .cardmarket, currencyCode: "EUR", variant: "reverse", low: 0.10),
                .init(market: .tcgPlayer, currencyCode: "USD", low: 0.01)
            ]),
            CardPricing(variantID: reverse.id, language: .italian, sourceProvider: .tcgDex, entries: [
                .init(market: .cardmarket, currencyCode: "EUR", low: 0.01)
            ])
        ]
        #expect(ExpansionCachedPriceLookup.values(records: records, requested: ids) == [base.id: 2.50])
        let wrongLanguage = CardPricing(variantID: base.id, language: .english, sourceProvider: .tcgDex, entries: records[0].entries)
        #expect(ExpansionCachedPriceLookup.values(records: [wrongLanguage], requested: ids).isEmpty)
    }

    @Test
    func testCardTraderPriorityHonorsExactMappingPreferencesAndExpiry() throws {
        let suite = "ExpansionPriceCacheTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let mappings = UserDefaultsCardTraderMappingStore(userDefaults: defaults)
        let quotes = UserDefaultsCardTraderQuoteCache(userDefaults: defaults)
        let base = priceFixture(suffix: "")
        let reverse = priceFixture(suffix: "__reverse")
        let slots = [base, reverse].map { card in
            CardCollectionSlot(identity: .init(setCode: card.setCode, collectorNumber: "003", functionalCardID: card.id),
                               representativeCard: card, variants: [card])
        }
        let now = Date(timeIntervalSince1970: 100_000)
        mappings.save(.init(variantID: base.id, blueprintID: 10, source: .automatic, confirmedAt: now))
        mappings.save(.init(variantID: reverse.id, blueprintID: 20, source: .userConfirmed, confirmedAt: now))
        let cardTraderPreferences = CardTraderPreferences(isEnabled: true)
        func saveQuote(blueprint: Int, age: TimeInterval, language: String = "it", cents: Int = 4900) {
            let request = CardTraderQuoteRequest(blueprintID: blueprint, languageCode: language, condition: .nearMintOrBetter)
            let offer = CardTraderOffer(blueprintID: blueprint, priceCents: cents, currencyCode: "EUR", quantity: 1,
                rawCondition: "Near Mint", rawLanguage: language, sellerUsername: nil, isZeroEligible: true)
            quotes.save(.init(blueprintID: blueprint, languageCode: language, condition: .nearMintOrBetter,
                zeroOffers: [offer], totalOfferCount: 1, zeroOfferCount: 1, fetchedAt: now.addingTimeInterval(-age),
                isFromDeviceCache: false), forKey: request.cacheKey)
        }
        saveQuote(blueprint: 10, age: 60)
        saveQuote(blueprint: 20, age: CardTraderQuote.deviceCacheTTL + 1)
        let request = ExpansionCachedPriceLookup.request(for: slots, preferences: .default)
        let result = ExpansionCachedPriceLookup.cardTraderValues(request: request, preferences: cardTraderPreferences,
            mappings: mappings, quotes: quotes, now: now)
        #expect(result == [base.id: 49])
        #expect(ExpansionCachedPriceLookup.preferred(cardTrader: result, cardmarket: [base.id: 0.02]) == [base.id: 49])
        var enabled = MarketplacePreferences.default
        enabled.international.isCardmarketEnabled = false
        let ctOnly = ExpansionCachedPriceLookup.request(for: slots, preferences: enabled)
        #expect(ctOnly.cardmarketIDs.isEmpty)
        #expect(ExpansionCachedPriceLookup.cardTraderValues(request: ctOnly, preferences: cardTraderPreferences,
            mappings: mappings, quotes: quotes, now: now) == result)
        enabled.languageCodes = ["en"]
        let englishOnly = ExpansionCachedPriceLookup.request(for: slots, preferences: enabled)
        #expect(ExpansionCachedPriceLookup.cardTraderValues(request: englishOnly, preferences: cardTraderPreferences,
            mappings: mappings, quotes: quotes, now: now).isEmpty)
        enabled.international.isCardTraderEnabled = false
        enabled.international.isCardmarketEnabled = true
        let cmOnly = ExpansionCachedPriceLookup.request(for: slots, preferences: enabled)
        #expect(cmOnly.cardTraderIDs.isEmpty)
        #expect(cmOnly.cardmarketIDs == [base.id])
        #expect(ExpansionCachedPriceLookup.cardTraderValues(request: cmOnly, preferences: cardTraderPreferences,
            mappings: mappings, quotes: quotes, now: now).isEmpty)
        #expect(ExpansionCachedPriceLookup.cardTraderValues(request: request, preferences: .disabled,
            mappings: mappings, quotes: quotes, now: now).isEmpty)
        saveQuote(blueprint: 20, age: 1, cents: 100)
        saveQuote(blueprint: 10, age: 1, cents: 0)
        let updated = ExpansionCachedPriceLookup.cardTraderValues(request: request, preferences: cardTraderPreferences,
            mappings: mappings, quotes: quotes, now: now)
        #expect(updated == [reverse.id: 1])
    }

    private func priceFixture(suffix: String) -> PokemonCard {
        let id = "sv10.5b-003_it-IT\(suffix)"
        return PokemonCard(
            id: id, identity: CardIdentity(variantID: id, functionalCardID: "demo", deckLimitID: "demo", localizedNameKey: "demo"),
            name: "Demo", cardType: .pokemon, language: .italian, setCode: "sv10.5b", setAbbreviation: "BLK",
            collectorNumber: CollectorNumber(full: "003/086", numerator: "003", denominator: "086", numeric: 3),
            foil: CardFoil(type: suffix.isEmpty ? "normal" : "reverse"), sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil)
        )
    }

    @Test
    func testAlbumCoverAndLastPartialPageDoNotConsumeCards() {
        let binder = ExpansionBinderPagination(count: 30, pockets: 9, skipFirstPage: true)
        #expect((binder.pageCount) == 5)
        #expect((binder.slotIndex(page: 0, pocket: 0)) == nil)
        #expect((binder.slotIndex(page: 1, pocket: 0)) == 0)
        #expect((binder.slotIndex(page: 4, pocket: 2)) == 29)
        #expect((binder.slotIndex(page: 4, pocket: 3)) == nil)
        #expect((binder.page(containing: 29)) == 4)
    }

    @Test
    func testAlbumReflowKeepsFirstVisibleCardOnNewPage() {
        let old = ExpansionBinderPagination(count: 161, pockets: 9, skipFirstPage: false)
        let new = ExpansionBinderPagination(count: 161, pockets: 12, skipFirstPage: true)
        let firstCard = 45
        let destination = new.preservingAnchor(from: old, page: 5)
        #expect(destination == (new.page(containing: firstCard)))
        #expect((ExpansionBinderPagination.normalizedNumber(" TG01 ")) == "TG1")
        #expect((ExpansionBinderPagination.normalizedNumber("#007a")) == "7A")
    }

    private func fixture(_ code: String, language: CardLanguage) -> CardSet {
        CardSet(
            id: code, code: code, name: code, abbreviation: code.uppercased(), language: language,
            recordsCount: 161, totalCount: 161, resourcePath: "", hash: "", seriesID: "me", sortOrder: 1
        )
    }
}
