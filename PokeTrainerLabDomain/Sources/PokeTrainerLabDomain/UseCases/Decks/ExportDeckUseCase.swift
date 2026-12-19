import Foundation

/// Plain-text decklist flavours. Both use the sectioned
/// `Pokémon: N` / `Trainer: N` / `Energy: N` layout with
/// `quantity name SET number` lines (official set abbreviation, not the
/// internal set code): that is what PTCG Live exports and what Limitless
/// decklist submission accepts. PTCGL additionally appends a
/// `Total Cards:` footer.
public enum DeckExportFormat: String, Sendable, Hashable, Codable, CaseIterable {
    case ptcgl
    case limitless
}

/// Renders a deck as importable plain text. Sections are sorted by name
/// inside each group; missing card metadata falls back to the variant id
/// so unresolved imports still round-trip through the import parser.
/// Card names are rendered as stored (the catalog language): PTCG Live
/// and Limitless resolve Trainer/Energy by English name, so a localised
/// catalog can still need the set code and number to resolve.
public struct ExportDeckUseCase: Sendable {
    public init() {}

    public func execute(
        deck: Deck,
        cardsByVariantID: [String: PokemonCard],
        format: DeckExportFormat = .ptcgl
    ) -> String {
        let sections: [(section: DeckSection, title: String)] = [
            (.pokemon, "Pokémon"),
            (.trainer, "Trainer"),
            (.energy, "Energy")
        ]
        var blocks: [String] = []
        var totalCards = 0
        for entry in sections {
            let deckCards = deck.cards
                .filter { $0.section == entry.section }
                .sorted { lhs, rhs in
                    let lhsName = cardsByVariantID[lhs.variantID]?.name ?? lhs.variantID
                    let rhsName = cardsByVariantID[rhs.variantID]?.name ?? rhs.variantID
                    return lhsName < rhsName
                }
            let sectionTotal = Int.saturatedSum(deckCards.map(\.quantity))
            totalCards = totalCards.saturatedAdding(sectionTotal)
            let lines = deckCards.map { line(for: $0, cardsByVariantID: cardsByVariantID) }
            blocks.append((["\(entry.title): \(sectionTotal)"] + lines).joined(separator: "\n"))
        }
        if format == .ptcgl {
            blocks.append("Total Cards: \(totalCards)")
        }
        return blocks.joined(separator: "\n\n")
    }

    private func line(for deckCard: DeckCard, cardsByVariantID: [String: PokemonCard]) -> String {
        guard let card = cardsByVariantID[deckCard.variantID] else {
            return "\(deckCard.quantity) \(deckCard.variantID)"
        }
        let abbreviation = card.setAbbreviation.isEmpty
            ? card.setCode.uppercased() : card.setAbbreviation.uppercased()
        return "\(deckCard.quantity) \(card.name) \(abbreviation) \(card.collectorNumber.numerator)"
    }
}
