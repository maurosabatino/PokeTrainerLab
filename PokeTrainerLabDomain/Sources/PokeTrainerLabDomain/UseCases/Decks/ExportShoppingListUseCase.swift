import Foundation

/// Renders a shopping list as plain text, one line per card, so it can be
/// copied or shared before going to the shop. Mirrors the
/// `quantity name SET number` shape of `ExportDeckUseCase` when a
/// representative printing is known, and falls back to the card name alone.
public struct ExportShoppingListUseCase: Sendable {
    public init() {}

    public func execute(
        shoppingList: ShoppingList,
        representativeCardsByDeckLimitID: [String: PokemonCard] = [:]
    ) -> String {
        shoppingList.items
            .map { item in
                guard let card = representativeCardsByDeckLimitID[item.deckLimitID] else {
                    return "\(item.missing) \(item.name)"
                }
                let setCode = card.setCode.uppercased()
                let number = card.collectorNumber.numerator
                return "\(item.missing) \(item.name) \(setCode) \(number)"
            }
            .joined(separator: "\n")
    }
}
