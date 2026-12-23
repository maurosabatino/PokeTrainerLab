import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

/// Slice E "Mercato" hero: best real price across CardTrader Zero
/// and cached Cardmarket/TCGplayer, absent prices never become 0.
@Suite(.serialized)
final class CardMarketHeroTests {
    private func pricing(entries: [CardPriceEntry]) -> CardPricing {
        CardPricing(
            variantID: "sv1-1_it-IT", language: .appDefault,
            sourceProvider: .tcgDex, entries: entries
        )
    }

    private func quote(cents: Int) -> CardTraderQuoteOutcome {
        .quote(CardTraderQuote(
            blueprintID: 42, languageCode: "it", condition: .nearMintOrBetter,
            zeroOffers: [CardTraderOffer(
                blueprintID: 42, priceCents: cents, currencyCode: "EUR",
                quantity: 1, rawCondition: "Near Mint", rawLanguage: "it",
                sellerUsername: "seller", isZeroEligible: true
            )],
            totalOfferCount: 1, zeroOfferCount: 1,
            fetchedAt: Date(timeIntervalSince1970: 4_000),
            isFromDeviceCache: false
        ))
    }

    @Test
    func test_bestIsCheapestEurofferAcrossSources() {
        let summary = CardMarketSummary.make(
            pricing: pricing(entries: [
                CardPriceEntry(
                    market: .cardmarket, currencyCode: "EUR",
                    low: 12.50, trend: 14.90
                ),
                CardPriceEntry(
                    market: .tcgPlayer, currencyCode: "USD",
                    low: 1.00, marketPrice: 16.40
                )
            ]),
            cardTraderOutcome: quote(cents: 1_099)
        )
        #expect((summary.best?.source) == .cardTraderZero)
        #expect((summary.best?.amount) == 10.99)
        #expect((summary.offers.count) == 3)
        let cardmarket = summary.offer(for: .cardmarket)
        #expect((cardmarket?.amount) == 12.50)
        #expect(isApproximatelyEqual(summary.delta(of: cardmarket ?? summary.offers[0]) ?? 0, 1.51, accuracy: 0.001))
        // USD is never delta-compared against the EUR hero.
        let tcgPlayer = summary.offer(for: .tcgPlayer)
        #expect(tcgPlayer != nil)
        #expect((summary.delta(of: tcgPlayer ?? summary.offers[0])) == nil)
    }

    @Test
    func test_zeroAndMissingPricesAreNeverOffers() {
        let summary = CardMarketSummary.make(
            pricing: pricing(entries: [
                CardPriceEntry(
                    market: .cardmarket, currencyCode: "EUR",
                    low: 0, average: 0, trend: 0
                ),
                CardPriceEntry(market: .tcgPlayer, currencyCode: "USD")
            ]),
            cardTraderOutcome: quote(cents: 0)
        )
        #expect(summary.offers.isEmpty)
        #expect((summary.best) == nil)
    }

    @Test
    func test_fallsBackToTrendWhenLowIsAbsentOrZero() {
        let summary = CardMarketSummary.make(
            pricing: pricing(entries: [
                CardPriceEntry(
                    market: .cardmarket, currencyCode: "EUR",
                    variant: "holo", low: 0, trend: 20.00
                )
            ]),
            cardTraderOutcome: .disabled
        )
        #expect((summary.best?.source) == .cardmarket)
        #expect((summary.best?.amount) == 20.00)
        #expect((summary.best?.variantLabel) == "holo")
    }

    @Test
    func test_usdOnlyHeroKeepsItsCurrency() {
        let summary = CardMarketSummary.make(
            pricing: pricing(entries: [
                CardPriceEntry(
                    market: .tcgPlayer, currencyCode: "USD",
                    low: 3.25, marketPrice: 4.00
                )
            ]),
            cardTraderOutcome: nil
        )
        #expect((summary.best?.source) == .tcgPlayer)
        #expect((summary.best?.currencyCode) == "USD")
        #expect((summary.best?.amount) == 3.25)
    }

    @Test
    func test_noSourcesMeansNoBest() {
        let summary = CardMarketSummary.make(
            pricing: nil, cardTraderOutcome: .noToken
        )
        #expect(summary.offers.isEmpty)
        #expect((summary.best) == nil)
    }

    @Test
    func inlineMinimumUsesOnlyFreshActualLowForExactBaseVariant() {
        let now = Date(timeIntervalSince1970: 100_000)
        let updated = ISO8601DateFormatter().string(from: now.addingTimeInterval(-3600))
        let stale = ISO8601DateFormatter().string(from: now.addingTimeInterval(-200_000))
        let data = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", updatedAt: updated, low: 2),
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", variant: "holo", updatedAt: updated, low: 0.1),
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", updatedAt: stale, low: 0.2),
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", updatedAt: updated, average: 0.3)
        ])
        let result = CardMarketSummary.minimumListing(for: data.variantID, language: .italian, pricing: data,
            cardTraderOutcome: nil, selection: MarketplaceCatalogSelection(), now: now)
        #expect(result?.amount == 2)
        let otherVariant = CardMarketSummary.minimumListing(for: data.variantID + "__reverse", language: .italian, pricing: data,
            cardTraderOutcome: nil, selection: MarketplaceCatalogSelection(), now: now)
        #expect(otherVariant == nil)
        let otherLanguage = CardMarketSummary.minimumListing(for: data.variantID, language: .english, pricing: data,
            cardTraderOutcome: nil, selection: MarketplaceCatalogSelection(), now: now)
        #expect(otherLanguage == nil)
        let disabled = CardMarketSummary.minimumListing(for: data.variantID, language: .italian, pricing: data,
            cardTraderOutcome: nil, selection: MarketplaceCatalogSelection(isCardmarketEnabled: false), now: now)
        #expect(disabled == nil)
    }

    @Test
    func inlineMinimumRejectsExpiredQuoteAndTrendOnly() {
        let now = Date(timeIntervalSince1970: 100_000)
        let data = pricing(entries: [CardPriceEntry(market: .cardmarket, currencyCode: "EUR",
            updatedAt: ISO8601DateFormatter().string(from: now), trend: 3)])
        let result = CardMarketSummary.minimumListing(for: data.variantID, language: data.language, pricing: data,
            cardTraderOutcome: quote(cents: 100), selection: MarketplaceCatalogSelection(), now: now)
        #expect(result == nil)
        let freshQuote = CardMarketSummary.minimumListing(for: data.variantID, language: data.language, pricing: nil,
            cardTraderOutcome: quote(cents: 100), selection: MarketplaceCatalogSelection(), now: Date(timeIntervalSince1970: 5_000))
        #expect(freshQuote?.amount == 1)
    }

    private var bothMarketsPricing: CardPricing {
        pricing(entries: [
            CardPriceEntry(
                market: .cardmarket, currencyCode: "EUR",
                low: 12.50, trend: 14.90
            ),
            CardPriceEntry(
                market: .tcgPlayer, currencyCode: "USD",
                low: 13.00, marketPrice: 16.40
            )
        ])
    }

    @Test
    func test_disabledCardTraderIsHiddenFromSummary() {
        let summary = CardMarketSummary.make(
            pricing: bothMarketsPricing,
            cardTraderOutcome: quote(cents: 1_099),
            selection: MarketplaceCatalogSelection(
                isCardTraderEnabled: false
            )
        )
        #expect((summary.offer(for: .cardTraderZero)) == nil)
        #expect((summary.best?.source) == .cardmarket)
    }

    @Test
    func test_disabledCardmarketIsHiddenFromSummary() {
        let summary = CardMarketSummary.make(
            pricing: bothMarketsPricing,
            cardTraderOutcome: quote(cents: 1_099),
            selection: MarketplaceCatalogSelection(
                isCardmarketEnabled: false
            )
        )
        #expect((summary.offer(for: .cardmarket)) == nil)
        #expect((summary.best?.source) == .cardTraderZero)
        // TCGplayer is not a selectable marketplace: it stays.
        #expect((summary.offer(for: .tcgPlayer)) != nil)
    }

    @Test
    func test_bothDisabledLeavesOnlyTcgPlayer() {
        let summary = CardMarketSummary.make(
            pricing: bothMarketsPricing,
            cardTraderOutcome: quote(cents: 1_099),
            selection: MarketplaceCatalogSelection(
                isCardTraderEnabled: false, isCardmarketEnabled: false
            )
        )
        #expect((summary.offers.map(\.source)) == [.tcgPlayer])
        #expect((summary.best?.source) == .tcgPlayer)
    }

    @Test
    func test_cardTraderPrimaryWinsExactPriceTie() {
        let summary = CardMarketSummary.make(
            pricing: pricing(entries: [
                CardPriceEntry(
                    market: .cardmarket, currencyCode: "EUR", low: 10.99
                )
            ]),
            cardTraderOutcome: quote(cents: 1_099)
        )
        #expect((summary.best?.source) == .cardTraderZero)
        #expect((summary.offers.map(\.source)) == [.cardTraderZero, .cardmarket])
    }
}
