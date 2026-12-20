import XCTest
@testable import PokeTrainerLabDomain

final class EvaluatePriceWatchUseCaseTests: XCTestCase {
    private let evaluator = EvaluatePriceWatchUseCase()

    private func item(
        threshold: Double, lastNotified: Double? = nil,
        language: CardLanguage = .appDefault
    ) -> PriceWatchItem {
        PriceWatchItem(
            variantID: "sv10-1", cardName: "Gengar ex", setCode: "sv10",
            collectorNumber: "1", language: language, hasStoredPricingSource: true,
            thresholdEUR: threshold, lastNotifiedPriceEUR: lastNotified
        )
    }

    private func pricing(entries: [CardPriceEntry]) -> CardPricing {
        CardPricing(
            variantID: "sv10-1", language: .appDefault, sourceProvider: .tcgDex,
            refreshedAt: "2026-12-18T00:00:00Z", entries: entries
        )
    }

    func testBelowThresholdUsesCardmarketLow() {
        let cached = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 39.9, trend: 45),
            CardPriceEntry(market: .tcgPlayer, currencyCode: "USD", low: 10)
        ])
        let alerts = evaluator.execute(items: [item(threshold: 40)], pricingByVariantID: ["sv10-1": cached])
        XCTAssertEqual(alerts.count, 1)
        XCTAssertEqual(alerts.first?.priceEUR, 39.9)
    }

    func testAboveThresholdAndMissingCacheDoNotAlert() {
        let cached = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 50)
        ])
        XCTAssertTrue(evaluator.execute(
            items: [item(threshold: 40)], pricingByVariantID: ["sv10-1": cached]
        ).isEmpty)
        XCTAssertTrue(evaluator.execute(items: [item(threshold: 40)], pricingByVariantID: [:]).isEmpty)
    }

    func testTrendFallbackAndNoCurrencyConversion() {
        let usdOnly = pricing(entries: [
            CardPriceEntry(market: .tcgPlayer, currencyCode: "USD", marketPrice: 5)
        ])
        XCTAssertNil(evaluator.cachedPriceEUR(pricing: usdOnly))
        let trendOnly = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", trend: 12.5)
        ])
        XCTAssertEqual(evaluator.cachedPriceEUR(pricing: trendOnly), 12.5)
    }

    func testNotificationDoesNotRepeatAtSamePriceButFiresOnFurtherDrop() {
        let cached = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 38)
        ])
        XCTAssertTrue(evaluator.notifiableAlerts(
            items: [item(threshold: 40, lastNotified: 38)], pricingByVariantID: ["sv10-1": cached]
        ).isEmpty)
        XCTAssertEqual(evaluator.notifiableAlerts(
            items: [item(threshold: 40, lastNotified: 39.5)], pricingByVariantID: ["sv10-1": cached]
        ).count, 1)
    }

    // Regression: Gengar cached at 0,00 EUR read as below a 46 EUR
    // threshold while the real Zero minimum was 49,63 EUR. Absent,
    // zero and non-positive figures are "no price".
    func testZeroOrAbsentCachedPriceIsNoPriceAndNeverAlerts() {
        for entry in [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 0),
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: -5),
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR"),
            CardPriceEntry(
                market: .cardmarket, currencyCode: "EUR",
                low: 0, average: 0, trend: 0
            )
        ] {
            let cached = pricing(entries: [entry])
            XCTAssertNil(evaluator.cachedPriceEUR(pricing: cached))
            XCTAssertTrue(evaluator.execute(
                items: [item(threshold: 46)], pricingByVariantID: ["sv10-1": cached]
            ).isEmpty)
            XCTAssertTrue(evaluator.notifiableAlerts(
                items: [item(threshold: 46)], pricingByVariantID: ["sv10-1": cached]
            ).isEmpty)
        }
        XCTAssertNil(evaluator.cachedPriceEUR(pricing: nil))
    }

    func testZeroLowFallsThroughToRealTrend() {
        let above = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 0, trend: 49.63)
        ])
        XCTAssertEqual(evaluator.cachedPriceEUR(pricing: above), 49.63)
        XCTAssertTrue(evaluator.execute(
            items: [item(threshold: 46)], pricingByVariantID: ["sv10-1": above]
        ).isEmpty)

        let below = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 0, trend: 44)
        ])
        let alerts = evaluator.notifiableAlerts(
            items: [item(threshold: 46)], pricingByVariantID: ["sv10-1": below]
        )
        XCTAssertEqual(alerts.map(\.priceEUR), [44])
    }

    // Marketplace preferences gate per catalog: Cardmarket off for
    // the international catalog silences the cached-price alert and
    // its notification, while a Japanese watch (own catalog, still
    // enabled) keeps alerting from the same cache.
    func testCardmarketDisabledForCatalogNeverAlertsOrNotifies() {
        let cached = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 38)
        ])
        var preferences = MarketplacePreferences.default
        preferences.setEnabled(false, for: .cardmarket, in: .international)
        let pricing = ["sv10-1": cached]
        XCTAssertTrue(evaluator.execute(
            items: [item(threshold: 40)], pricingByVariantID: pricing,
            preferences: preferences
        ).isEmpty)
        XCTAssertTrue(evaluator.notifiableAlerts(
            items: [item(threshold: 40)], pricingByVariantID: pricing,
            preferences: preferences
        ).isEmpty)
        XCTAssertEqual(evaluator.notifiableAlerts(
            items: [item(threshold: 40, language: .japanese)],
            pricingByVariantID: pricing, preferences: preferences
        ).count, 1)
        // Disabling CardTrader alone does not gate the Cardmarket cache.
        var traderOff = MarketplacePreferences.default
        traderOff.setEnabled(false, for: .cardTrader, in: .international)
        XCTAssertEqual(evaluator.execute(
            items: [item(threshold: 40)], pricingByVariantID: pricing,
            preferences: traderOff
        ).count, 1)
    }

    func testLegacyZeroLastNotifiedDoesNotSuppressRealAlert() {
        let cached = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 44)
        ])
        XCTAssertEqual(evaluator.notifiableAlerts(
            items: [item(threshold: 46, lastNotified: 0)],
            pricingByVariantID: ["sv10-1": cached]
        ).count, 1)
    }
}
