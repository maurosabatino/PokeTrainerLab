import Foundation

enum DeckValidationIssue: Hashable {
    case invalidTotalCards(current: Int, expected: Int)
    case tooManyCopies(deckLimitID: String, quantity: Int, maximum: Int)
    case tooManyAceSpec(quantity: Int, maximum: Int)
    case tooManyRadiant(quantity: Int, maximum: Int)
    case unresolvedVariant(variantID: PokemonCard.ID)
    case illegalInFormat(cardName: String, regulationMark: String?)
}
