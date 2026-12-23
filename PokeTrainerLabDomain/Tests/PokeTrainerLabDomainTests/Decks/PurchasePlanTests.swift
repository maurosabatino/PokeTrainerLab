import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class PurchasePlanTests {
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

    @Test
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

        #expect((plan.lines.map(\.item.deckLimitID)) == ["cheap", "expensive", "unpriced"])
        #expect((plan.lines[0].fitsBudget) == true)
        #expect((plan.lines[1].fitsBudget) == false)
        #expect((plan.lines[2].fitsBudget) == nil)
        #expect(isApproximatelyEqual(plan.estimatedTotalEUR, 23, accuracy: 0.0001))
        #expect(isApproximatelyEqual(plan.remainingBudgetEUR ?? 0, -18, accuracy: 0.0001))
        #expect((plan.unpricedLineCount) == 1)
    }

    @Test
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

        #expect((plan.lines.first?.unitPriceEUR) == nil)
        #expect((plan.lines.first?.fitsBudget) == nil)
        #expect((plan.remainingBudgetEUR) == nil)
        #expect((plan.estimatedTotalEUR) == 0)
    }

    @Test
    func testMarketplaceSearchURLsEncodeCardName() {
        let cardTrader = MarketplaceSearch.cardTrader.searchURL(cardName: "Pikachu ex")
        let cardmarket = MarketplaceSearch.cardmarket.searchURL(cardName: "Pikachu ex")

        #expect((cardTrader?.host) == "www.cardtrader.com")
        #expect(cardTrader?.absoluteString.contains("search=Pikachu%20ex") == true)
        #expect((cardmarket?.host) == "www.cardmarket.com")
        #expect(cardmarket?.absoluteString.contains("searchString=Pikachu%20ex") == true)
        #expect((MarketplaceSearch.cardmarket.searchURL(cardName: "  ")) == nil)
    }
}
