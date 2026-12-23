import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class EvaluatePriceWatchUseCaseTests {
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

    @Test
    func testBelowThresholdUsesCardmarketLow() {
        let cached = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 39.9, trend: 45),
            CardPriceEntry(market: .tcgPlayer, currencyCode: "USD", low: 10)
        ])
        let alerts = evaluator.execute(items: [item(threshold: 40)], pricingByVariantID: ["sv10-1": cached])
        #expect((alerts.count) == 1)
        #expect((alerts.first?.priceEUR) == 39.9)
    }

    @Test
    func testAboveThresholdAndMissingCacheDoNotAlert() {
        let cached = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 50)
        ])
        #expect(evaluator.execute(
            items: [item(threshold: 40)], pricingByVariantID: ["sv10-1": cached]
        ).isEmpty)
        #expect(evaluator.execute(items: [item(threshold: 40)], pricingByVariantID: [:]).isEmpty)
    }

    @Test
    func testTrendFallbackAndNoCurrencyConversion() {
        let usdOnly = pricing(entries: [
            CardPriceEntry(market: .tcgPlayer, currencyCode: "USD", marketPrice: 5)
        ])
        #expect((evaluator.cachedPriceEUR(pricing: usdOnly)) == nil)
        let trendOnly = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", trend: 12.5)
        ])
        #expect((evaluator.cachedPriceEUR(pricing: trendOnly)) == 12.5)
    }

    @Test
    func testNotificationDoesNotRepeatAtSamePriceButFiresOnFurtherDrop() {
        let cached = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 38)
        ])
        #expect(evaluator.notifiableAlerts(
            items: [item(threshold: 40, lastNotified: 38)], pricingByVariantID: ["sv10-1": cached]
        ).isEmpty)
        #expect((evaluator.notifiableAlerts(
            items: [item(threshold: 40, lastNotified: 39.5)], pricingByVariantID: ["sv10-1": cached]
        ).count) == 1)
    }

    // Regression: Gengar cached at 0,00 EUR read as below a 46 EUR
    // threshold while the real Zero minimum was 49,63 EUR. Absent,
    // zero and non-positive figures are "no price".
    @Test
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
            #expect((evaluator.cachedPriceEUR(pricing: cached)) == nil)
            #expect(evaluator.execute(
                items: [item(threshold: 46)], pricingByVariantID: ["sv10-1": cached]
            ).isEmpty)
            #expect(evaluator.notifiableAlerts(
                items: [item(threshold: 46)], pricingByVariantID: ["sv10-1": cached]
            ).isEmpty)
        }
        #expect((evaluator.cachedPriceEUR(pricing: nil)) == nil)
    }

    @Test
    func testZeroLowFallsThroughToRealTrend() {
        let above = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 0, trend: 49.63)
        ])
        #expect((evaluator.cachedPriceEUR(pricing: above)) == 49.63)
        #expect(evaluator.execute(
            items: [item(threshold: 46)], pricingByVariantID: ["sv10-1": above]
        ).isEmpty)

        let below = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 0, trend: 44)
        ])
        let alerts = evaluator.notifiableAlerts(
            items: [item(threshold: 46)], pricingByVariantID: ["sv10-1": below]
        )
        #expect((alerts.map(\.priceEUR)) == [44])
    }

    // Marketplace preferences gate per catalog: Cardmarket off for
    // the international catalog silences the cached-price alert and
    // its notification, while a Japanese watch (own catalog, still
    // enabled) keeps alerting from the same cache.
    @Test
    func testCardmarketDisabledForCatalogNeverAlertsOrNotifies() {
        let cached = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 38)
        ])
        var preferences = MarketplacePreferences.default
        preferences.setEnabled(false, for: .cardmarket, in: .international)
        let pricing = ["sv10-1": cached]
        #expect(evaluator.execute(
            items: [item(threshold: 40)], pricingByVariantID: pricing,
            preferences: preferences
        ).isEmpty)
        #expect(evaluator.notifiableAlerts(
            items: [item(threshold: 40)], pricingByVariantID: pricing,
            preferences: preferences
        ).isEmpty)
        #expect((evaluator.notifiableAlerts(
            items: [item(threshold: 40, language: .japanese)],
            pricingByVariantID: pricing, preferences: preferences
        ).count) == 1)
        // Disabling CardTrader alone does not gate the Cardmarket cache.
        var traderOff = MarketplacePreferences.default
        traderOff.setEnabled(false, for: .cardTrader, in: .international)
        #expect((evaluator.execute(
            items: [item(threshold: 40)], pricingByVariantID: pricing,
            preferences: traderOff
        ).count) == 1)
    }

    @Test
    func testLegacyZeroLastNotifiedDoesNotSuppressRealAlert() {
        let cached = pricing(entries: [
            CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 44)
        ])
        #expect((evaluator.notifiableAlerts(
            items: [item(threshold: 46, lastNotified: 0)],
            pricingByVariantID: ["sv10-1": cached]
        ).count) == 1)
    }
}
