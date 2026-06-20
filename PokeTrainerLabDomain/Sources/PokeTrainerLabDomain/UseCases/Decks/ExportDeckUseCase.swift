import Foundation

/// Renders a deck as PTCGL-compatible plain text. Sections are sorted by name
/// inside each group; missing card metadata falls back to the variant id so
/// unresolved imports still round-trip cleanly.
public struct ExportDeckUseCase: Sendable {
    public init() {}

    public func execute(deck: Deck, cardsByVariantID: [String: PokemonCard]) -> String {
        let sectionOrder: [DeckSection] = [.pokemon, .trainer, .energy]
        var groups: [String] = []
        var pokemonCount = 0
        var trainerCount = 0
        var energyCount = 0

        for section in sectionOrder {
            let deckCards = deck.cards
                .filter { $0.section == section }
                .sorted { lhs, rhs in
                    let lhsName = cardsByVariantID[lhs.variantID]?.name ?? lhs.variantID
                    let rhsName = cardsByVariantID[rhs.variantID]?.name ?? rhs.variantID
                    return lhsName < rhsName
                }
            guard !deckCards.isEmpty else { continue }
            let lines = deckCards.map { deckCard -> String in
                guard let card = cardsByVariantID[deckCard.variantID] else {
                    return "\(deckCard.quantity) \(deckCard.variantID)"
                }
                let setCode = card.setCode.uppercased()
                let number = card.collectorNumber.numerator
                return "\(deckCard.quantity) \(card.name) \(setCode) \(number)"
            }
            groups.append(lines.joined(separator: "\n"))
            let total = deckCards.reduce(0) { $0 + $1.quantity }
            switch section {
            case .pokemon: pokemonCount += total
            case .trainer: trainerCount += total
            case .energy: energyCount += total
            case .unknown: break
            }
        }

        let header = "Pokémon: \(pokemonCount)\nTrainer: \(trainerCount)\nEnergia: \(energyCount)"
        if groups.isEmpty { return header }
        return ([header] + groups).joined(separator: "\n\n")
    }
}
