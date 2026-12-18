import XCTest
@testable import PokeTrainerLabDomain

final class EvaluatePriceWatchUseCaseTests: XCTestCase {
    private let evaluator = EvaluatePriceWatchUseCase()

    private func item(threshold: Double, lastNotified: Double? = nil) -> PriceWatchItem {
        PriceWatchItem(
            variantID: "sv10-1", cardName: "Gengar ex", setCode: "sv10",
            collectorNumber: "1", language: .appDefault, hasStoredPricingSource: true,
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
}
