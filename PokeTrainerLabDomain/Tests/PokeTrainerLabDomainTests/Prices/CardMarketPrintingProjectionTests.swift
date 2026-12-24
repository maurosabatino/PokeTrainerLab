import Foundation
import Testing
@testable import PokeTrainerLabDomain

struct CardMarketPrintingProjectionTests {
    private let base = "sv10.5b-100_it-IT"
    private let date = Date(timeIntervalSince1970: 1_798_000_000)

    private func printing(_ suffix: String = "", foil: String? = nil, language: CardLanguage = .italian) -> PokemonCard {
        TestCardFactory.make(.init(
            id: "sv10.5b-100_\(language.identifier)" + suffix,
            name: "Volcarona",
            setCode: "sv10.5b",
            setAbbreviation: "BLK",
            collectorNumberFull: "100/086",
            collectorNumberNumerator: "100",
            collectorNumberDenominator: "086",
            collectorNumberNumeric: 100,
            foil: foil.map { CardFoil(type: $0) },
            language: language
        ))
    }

    private func pricing(_ entries: [CardPriceEntry], language: CardLanguage = .italian,
                         products: [String: Int]? = nil) -> CardPricing {
        CardPricing(variantID: "sv10.5b-100_\(language.identifier)", language: language,
                    sourceProvider: .tcgDex, entries: entries, cardmarketProductIDsByPrinting: products)
    }

    @Test
    func intrinsicHoloIsTheBaseNotAFakeStandardAndReverseDoesNotExist() {
        let card = printing(foil: "holo")
        let projection = CardMarketPrintingProjection(card: card, variants: [card])
        let data = pricing([
            .init(market: .cardmarket, currencyCode: "EUR", low: 34.99, trend: 45.02),
            .init(market: .cardmarket, currencyCode: "EUR", variant: "holo", low: 0, trend: 1),
            .init(market: .tcgPlayer, currencyCode: "USD", variant: "holofoil", marketPrice: 44.46),
            .init(market: .tcgPlayer, currencyCode: "USD", variant: "normal", low: 1)
        ])
        let rows = projection.rows(from: data, selection: MarketplaceCatalogSelection())
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0.card.identity.variantID == base })
        #expect(rows.first { $0.entry.market == .cardmarket }?.entry.low == 34.99)
        #expect(rows.first { $0.entry.market == .tcgPlayer }?.entry.marketPrice == 44.46)
        #expect(projection.rows(from: data, selection: .init(isCardmarketEnabled: false)).count == 1)
    }

    @Test
    func foilBucketRequiresPlainReverseAndDoesNotPriceNamedParallel() {
        let regular = printing()
        let reverse = printing("__reverse", foil: "reverse")
        let ball = printing("__reverse+foil-masterball", foil: "reverse+foil-masterball")
        let wrongLanguage = printing("__reverse", foil: "reverse", language: .english)
        let data = pricing([
            .init(market: .cardmarket, currencyCode: "EUR", productID: "456", low: 1),
            .init(market: .cardmarket, currencyCode: "EUR", productID: "456", variant: "holo", low: 2),
            .init(market: .tcgPlayer, currencyCode: "USD", variant: "reverse-holofoil", marketPrice: 3)
        ])
        let projection = CardMarketPrintingProjection(card: regular, variants: [regular, reverse, ball, wrongLanguage])
        let rows = projection.rows(from: data, selection: MarketplaceCatalogSelection())
        #expect(rows.count == 3)
        #expect(rows.filter { $0.card.identity.variantID == reverse.identity.variantID }.count == 2)
        #expect(rows.allSatisfy { $0.card.identity.variantID != ball.identity.variantID })
        let onlyBall = CardMarketPrintingProjection(card: regular, variants: [regular, ball])
        #expect(onlyBall.rows(from: data, selection: MarketplaceCatalogSelection()).count == 1)
        let wrongProduct = pricing(data.entries, products: [base: 456, reverse.identity.variantID: 999])
        #expect(projection.rows(from: wrongProduct, selection: MarketplaceCatalogSelection())
            .filter { $0.entry.market == .cardmarket }.count == 1)
        #expect(projection.rows(from: pricing(data.entries, language: .english), selection: MarketplaceCatalogSelection()).isEmpty)
    }

    @Test
    func ambiguousFinishAndEmptyPricesProduceNoRows() {
        let baseCard = printing()
        let reverseA = printing("__reverse", foil: "reverse")
        let reverseB = printing("__reverse2", foil: "reverse")
        let data = pricing([
            .init(market: .cardmarket, currencyCode: "EUR", low: 0, trend: -.infinity),
            .init(market: .cardmarket, currencyCode: "EUR", variant: "holo", low: 2),
            .init(market: .tcgPlayer, currencyCode: "USD", variant: "reverse-holofoil", low: 3)
        ])
        let projection = CardMarketPrintingProjection(card: baseCard, variants: [baseCard, reverseA, reverseB])
        #expect(projection.rows(from: data, selection: MarketplaceCatalogSelection()).isEmpty)
    }

    @Test
    func historyUsesRealPrintingAndSeparatesProviderCurrencyLanguageCondition() {
        let standard = printing()
        let reverse = printing("__reverse", foil: "reverse")
        let projection = CardMarketPrintingProjection(card: standard, variants: [standard, reverse])
        func snapshot(_ id: String, _ amount: Double, _ source: PriceSnapshotSource,
                      label: String? = nil, language: String = "it-IT", currency: String = "EUR",
                      condition: String? = nil, variant: String? = nil, offset: TimeInterval = 0) -> PriceSnapshot {
            .init(id: id, variantID: variant ?? base, source: source, amount: amount,
                  currencyCode: currency, capturedAt: date.addingTimeInterval(offset),
                  languageCode: language, condition: condition, variantLabel: label)
        }
        let raw = [
            snapshot("base", 10, .tcgdexCardmarket),
            snapshot("reverse", 20, .tcgdexCardmarket, label: "holo"),
            snapshot("reverse-day2", 21, .tcgdexCardmarket, label: "holo", offset: 86400),
            snapshot("reverse-alias", 21, .tcgdexCardmarket, label: "reverse", offset: 86400),
            snapshot("bogus", 999, .tcgdexCardmarket, label: "rainbow"),
            snapshot("zero", 0, .tcgdexCardmarket, label: "holo", offset: 2 * 86400),
            snapshot("wrong-language", 100, .tcgdexCardmarket, language: "en-US"),
            snapshot("ct-it", 15, .cardTraderZero, language: "it", condition: "Near Mint+"),
            snapshot("ct-en", 16, .cardTraderZero, language: "en", condition: "Near Mint+"),
            snapshot("ct-mint", 17, .cardTraderZero, language: "it", condition: "Mint"),
            snapshot("us", 14, .tcgdexTCGplayer, label: "normal", currency: "USD")
        ]
        let valid = projection.history(from: raw, selection: MarketplaceCatalogSelection())
        #expect(valid.count == 7)
        let series = DeepCollectionUseCase().priceSeries(snapshots: valid, now: date.addingTimeInterval(3 * 86400))
        #expect(series.count == 6)
        let reverseSeries = series.first { $0.variantID == reverse.identity.variantID }
        #expect(reverseSeries?.points.map(\.amount) == [20, 21])
        #expect(series.filter { $0.source == .cardTraderZero }.count == 3)
        #expect(projection.history(from: raw, selection: .init(isCardTraderEnabled: false, isCardmarketEnabled: false)).count == 1)
    }

    @Test
    func zeroTrendFallsBackToActualPriceAndNoZeroObservationsAreCaptured() {
        let data = pricing([
            .init(market: .cardmarket, currencyCode: "EUR", low: 2, trend: 0),
            .init(market: .cardmarket, currencyCode: "EUR", variant: "holo", low: 0, trend: 0)
        ])
        let snapshots = DeepCollectionUseCase().snapshots(from: data, capturedAt: date)
        #expect(snapshots.map(\.amount) == [2])
    }

    @Test
    func suspectMixedStampAggregateIsWithheldButOrdinaryAndUSPricesSurvive() {
        let regular = printing()
        let reverse = printing("__reverse", foil: "reverse")
        let stamp = printing("__normal+stamp-promo", foil: "normal+stamp-promo")
        let data = pricing([
            .init(market: .cardmarket, currencyCode: "EUR", productID: "123", low: 60, trend: 15, average1: 0.05),
            .init(market: .tcgPlayer, currencyCode: "USD", variant: "normal", low: 0.01)
        ])
        let mixed = CardMarketPrintingProjection(card: regular, variants: [regular, reverse, stamp])
        #expect(mixed.rows(from: data, selection: MarketplaceCatalogSelection()).map(\.entry.market) == [.tcgPlayer])
        let ordinary = CardMarketPrintingProjection(card: regular, variants: [regular, reverse])
        #expect(ordinary.rows(from: data, selection: MarketplaceCatalogSelection()).count == 2)
        let mapMissingPrinting = pricing(data.entries, products: [reverse.identity.variantID: 123])
        #expect(ordinary.rows(from: mapMissingPrinting, selection: MarketplaceCatalogSelection()).count == 1)
        let mapExact = pricing(data.entries, products: [regular.identity.variantID: 123, reverse.identity.variantID: 123])
        #expect(ordinary.rows(from: mapExact, selection: MarketplaceCatalogSelection()).count == 2)
    }


    @Test
    func quarantineSuppressesOnlyCurrentPrintingCardmarketHistory() {
        let regular = printing()
        let stamp = printing("__normal+stamp-promo", foil: "normal+stamp-promo")
        let projection = CardMarketPrintingProjection(card: regular, variants: [regular, stamp])
        let history: [PriceSnapshot] = [
            .init(id: "cm", variantID: base, source: .tcgdexCardmarket, amount: 59.9,
                  currencyCode: "EUR", capturedAt: date, languageCode: "it-IT"),
            .init(id: "ct", variantID: base, source: .cardTraderZero, amount: 0.02,
                  currencyCode: "EUR", capturedAt: date, languageCode: "it"),
            .init(id: "us", variantID: base, source: .tcgdexTCGplayer, amount: 0.01,
                  currencyCode: "USD", capturedAt: date, languageCode: "it-IT", variantLabel: "normal")
        ]
        let quarantined = CardmarketPrintingSafety.quarantine(pricing([]))
        let selection = MarketplaceCatalogSelection()
        #expect(projection.history(from: history, selection: selection, pricing: quarantined).count == 2)
        #expect(projection.history(from: history, selection: selection).count == 2)
        #expect(projection.history(from: history, selection: selection, pricing: pricing([])).count == 3)
        let foreign = CardmarketPrintingSafety.quarantine(pricing([], language: .english))
        #expect(projection.history(from: history, selection: selection, pricing: foreign).count == 3)
    }

}
