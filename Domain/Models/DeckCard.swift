import Foundation

struct DeckCard: Identifiable, Hashable, Codable {
    let id: UUID
    let variantID: PokemonCard.ID
    let functionalCardID: String
    let deckLimitID: String
    let section: DeckSection
    var quantity: Int

    init(
        id: UUID = UUID(),
        variantID: PokemonCard.ID,
        functionalCardID: String,
        deckLimitID: String,
        section: DeckSection,
        quantity: Int
    ) {
        self.id = id
        self.variantID = variantID
        self.functionalCardID = functionalCardID
        self.deckLimitID = deckLimitID
        self.section = section
        self.quantity = quantity
    }
}
