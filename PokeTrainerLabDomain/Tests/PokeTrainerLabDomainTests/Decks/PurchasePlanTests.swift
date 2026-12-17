import XCTest
@testable import PokeTrainerLabDomain

final class PurchasePlanTests: XCTestCase {
    private func item(id: String, name: String, missing: Int) -> ShoppingListItem {
        ShoppingListItem(
            deckLimitID: id, name: name,
            required: missing, owned: 0, deckNames: ["Deck"]
        )
    }

    private func pricing(
        variantID: String,
        entries: [CardPriceEntry]
    ) -> CardPricing {
        CardPricing(
            variantID: variantID, language: .english,
            sourceProvider: .tcgDex, refreshedAt: "2026-12-01", entries: entries
        )
    }

    func testPlanOrdersCheapestFirstAndMarksBudgetPrefix() {
        let list = ShoppingList(items: [
            item(id: "expensive", name: "Expensive", missing: 2),
            item(id: "cheap", name: "Cheap", missing: 1),
            item(id: "unpriced", name: "Unpriced", missing: 1)
        ])
        let plan = BuildPurchasePlanUseCase().execute(.init(
            shoppingList: list,
            pricingByDeckLimitID: [
                "expensive": pricing(variantID: "e1", entries: [
                    CardPriceEntry(market: .cardmarket, currencyCode: "EUR", trend: 10)
                ]),
                "cheap": pricing(variantID: "c1", entries: [
                    CardPriceEntry(market: .cardmarket, currencyCode: "EUR", marketPrice: 3)
                ])
            ],
            budgetEUR: 5
        ))

        XCTAssertEqual(plan.lines.map(\.item.deckLimitID), ["cheap", "expensive", "unpriced"])
        XCTAssertEqual(plan.lines[0].fitsBudget, true)
        XCTAssertEqual(plan.lines[1].fitsBudget, false)
        XCTAssertNil(plan.lines[2].fitsBudget)
        XCTAssertEqual(plan.estimatedTotalEUR, 23, accuracy: 0.0001)
        XCTAssertEqual(plan.remainingBudgetEUR ?? 0, -18, accuracy: 0.0001)
        XCTAssertEqual(plan.unpricedLineCount, 1)
    }

    func testUSDOnlyPricingStaysUnpricedAndNoBudgetMeansNoFitsFlag() {
        let list = ShoppingList(items: [item(id: "a", name: "A", missing: 1)])
        let plan = BuildPurchasePlanUseCase().execute(.init(
            shoppingList: list,
            pricingByDeckLimitID: [
                "a": pricing(variantID: "a1", entries: [
                    CardPriceEntry(market: .tcgPlayer, currencyCode: "USD", marketPrice: 9)
                ])
            ],
            budgetEUR: nil
        ))

        XCTAssertNil(plan.lines.first?.unitPriceEUR)
        XCTAssertNil(plan.lines.first?.fitsBudget)
        XCTAssertNil(plan.remainingBudgetEUR)
        XCTAssertEqual(plan.estimatedTotalEUR, 0)
    }

    func testMarketplaceSearchURLsEncodeCardName() {
        let cardTrader = MarketplaceSearch.cardTrader.searchURL(cardName: "Pikachu ex")
        let cardmarket = MarketplaceSearch.cardmarket.searchURL(cardName: "Pikachu ex")

        XCTAssertEqual(cardTrader?.host, "www.cardtrader.com")
        XCTAssertTrue(cardTrader?.absoluteString.contains("search=Pikachu%20ex") == true)
        XCTAssertEqual(cardmarket?.host, "www.cardmarket.com")
        XCTAssertTrue(cardmarket?.absoluteString.contains("searchString=Pikachu%20ex") == true)
        XCTAssertNil(MarketplaceSearch.cardmarket.searchURL(cardName: "  "))
    }
}
