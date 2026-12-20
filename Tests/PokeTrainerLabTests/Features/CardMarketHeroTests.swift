import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

/// Slice E "Mercato" hero: best real price across CardTrader Zero
/// and cached Cardmarket/TCGplayer, absent prices never become 0.
final class CardMarketHeroTests: XCTestCase {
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
        XCTAssertEqual(summary.best?.source, .cardTraderZero)
        XCTAssertEqual(summary.best?.amount, 10.99)
        XCTAssertEqual(summary.offers.count, 3)
        let cardmarket = summary.offer(for: .cardmarket)
        XCTAssertEqual(cardmarket?.amount, 12.50)
        XCTAssertEqual(
            summary.delta(of: cardmarket ?? summary.offers[0]) ?? 0,
            1.51, accuracy: 0.001
        )
        // USD is never delta-compared against the EUR hero.
        let tcgPlayer = summary.offer(for: .tcgPlayer)
        XCTAssertNotNil(tcgPlayer)
        XCTAssertNil(summary.delta(of: tcgPlayer ?? summary.offers[0]))
    }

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
        XCTAssertTrue(summary.offers.isEmpty)
        XCTAssertNil(summary.best)
    }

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
        XCTAssertEqual(summary.best?.source, .cardmarket)
        XCTAssertEqual(summary.best?.amount, 20.00)
        XCTAssertEqual(summary.best?.variantLabel, "holo")
    }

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
        XCTAssertEqual(summary.best?.source, .tcgPlayer)
        XCTAssertEqual(summary.best?.currencyCode, "USD")
        XCTAssertEqual(summary.best?.amount, 3.25)
    }

    func test_noSourcesMeansNoBest() {
        let summary = CardMarketSummary.make(
            pricing: nil, cardTraderOutcome: .noToken
        )
        XCTAssertTrue(summary.offers.isEmpty)
        XCTAssertNil(summary.best)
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

    func test_disabledCardTraderIsHiddenFromSummary() {
        let summary = CardMarketSummary.make(
            pricing: bothMarketsPricing,
            cardTraderOutcome: quote(cents: 1_099),
            selection: MarketplaceCatalogSelection(
                isCardTraderEnabled: false
            )
        )
        XCTAssertNil(summary.offer(for: .cardTraderZero))
        XCTAssertEqual(summary.best?.source, .cardmarket)
    }

    func test_disabledCardmarketIsHiddenFromSummary() {
        let summary = CardMarketSummary.make(
            pricing: bothMarketsPricing,
            cardTraderOutcome: quote(cents: 1_099),
            selection: MarketplaceCatalogSelection(
                isCardmarketEnabled: false
            )
        )
        XCTAssertNil(summary.offer(for: .cardmarket))
        XCTAssertEqual(summary.best?.source, .cardTraderZero)
        // TCGplayer is not a selectable marketplace: it stays.
        XCTAssertNotNil(summary.offer(for: .tcgPlayer))
    }

    func test_bothDisabledLeavesOnlyTcgPlayer() {
        let summary = CardMarketSummary.make(
            pricing: bothMarketsPricing,
            cardTraderOutcome: quote(cents: 1_099),
            selection: MarketplaceCatalogSelection(
                isCardTraderEnabled: false, isCardmarketEnabled: false
            )
        )
        XCTAssertEqual(summary.offers.map(\.source), [.tcgPlayer])
        XCTAssertEqual(summary.best?.source, .tcgPlayer)
    }

    func test_cardTraderPrimaryWinsExactPriceTie() {
        let summary = CardMarketSummary.make(
            pricing: pricing(entries: [
                CardPriceEntry(
                    market: .cardmarket, currencyCode: "EUR", low: 10.99
                )
            ]),
            cardTraderOutcome: quote(cents: 1_099)
        )
        XCTAssertEqual(summary.best?.source, .cardTraderZero)
        XCTAssertEqual(
            summary.offers.map(\.source), [.cardTraderZero, .cardmarket]
        )
    }
}
