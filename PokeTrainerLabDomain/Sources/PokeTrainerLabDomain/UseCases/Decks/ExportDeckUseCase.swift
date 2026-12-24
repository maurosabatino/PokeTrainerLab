import Foundation

/// Plain-text decklist flavours. Both use the sectioned
/// `Pokémon: N` / `Trainer: N` / `Energy: N` layout with
/// `quantity name SET number` lines (official set abbreviation, not the
/// internal set code): that is what PTCG Live exports and what Limitless
/// decklist submission accepts. PTCGL additionally appends a
/// `Total Cards:` footer.
///
/// Unresolved import lines and deck cards whose catalog metadata is
/// missing are never dropped: they are exported in a declared
/// `Unresolved / Unknown: N` section (counted in the total), which the
/// import parser reads back as section `.unknown`. A deck with such a
/// section is therefore visibly incomplete instead of silently short.
public enum DeckExportFormat: String, Sendable, Hashable, Codable, CaseIterable {
    case ptcgl
    case limitless
}

/// Renders a deck as importable plain text. Grouping follows the
/// catalog `cardType` when the card is known (a mis-filed deck card
/// exports in its real section); duplicate printings merge.
public struct ExportDeckUseCase: Sendable {
    public init() {}

    public func execute(
        deck: Deck,
        cardsByVariantID: [String: PokemonCard],
        format: DeckExportFormat = .ptcgl
    ) -> String {
        let rows = DeckExportRows.make(deck: deck, cardsByVariantID: cardsByVariantID)
        let sections: [(section: DeckSection, title: String)] = [
            (.pokemon, "Pokémon"),
            (.trainer, "Trainer"),
            (.energy, "Energy")
        ]
        var blocks: [String] = []
        var totalCards = 0
        for entry in sections {
            let sectionRows = rows.filter { $0.section == entry.section && $0.status == .resolved }
            let sectionTotal = Int.saturatedSum(sectionRows.map(\.quantity))
            totalCards = totalCards.saturatedAdding(sectionTotal)
            let lines = sectionRows.map { $0.textLine }
            blocks.append((["\(entry.title): \(sectionTotal)"] + lines).joined(separator: "\n"))
        }
        let unresolvedRows = rows.filter { $0.status != .resolved }
        if !unresolvedRows.isEmpty {
            let unresolvedTotal = Int.saturatedSum(unresolvedRows.map(\.quantity))
            totalCards = totalCards.saturatedAdding(unresolvedTotal)
            let lines = unresolvedRows.map { $0.textLine }
            blocks.append((["Unresolved / Unknown: \(unresolvedTotal)"] + lines).joined(separator: "\n"))
        }
        if format == .ptcgl {
            blocks.append("Total Cards: \(totalCards)")
        }
        return blocks.joined(separator: "\n\n")
    }
}

/// One exportable deck row, shared by the text, CSV and JSON exports so
/// the three formats can never disagree about what the deck contains.
struct DeckExportRow: Sendable, Hashable {
    enum Status: String, Sendable, Hashable, Codable {
        case resolved
        case unresolved
        case unknown
    }

    let quantity: Int
    let name: String
    let setCode: String
    let collectorNumber: String
    let section: DeckSection
    let status: Status
    let variantID: String?

    var textLine: String {
        if setCode.isEmpty || collectorNumber.isEmpty {
            return "\(quantity) \(name)"
        }
        return "\(quantity) \(name) \(setCode) \(collectorNumber)"
    }
}

enum DeckExportRows {
    static func make(deck: Deck, cardsByVariantID: [String: PokemonCard]) -> [DeckExportRow] {
        var resolved: [DeckExportRow] = []
        var unknown: [DeckExportRow] = []
        // Merge duplicate deck cards for the same variant.
        var quantitiesByVariantID: [String: Int] = [:]
        var order: [String] = []
        for deckCard in deck.cards {
            if quantitiesByVariantID[deckCard.variantID] == nil {
                order.append(deckCard.variantID)
            }
            quantitiesByVariantID[deckCard.variantID] =
                (quantitiesByVariantID[deckCard.variantID] ?? 0).saturatedAdding(deckCard.quantity)
        }
        let sectionByVariantID = Dictionary(
            deck.cards.map { ($0.variantID, $0.section) },
            uniquingKeysWith: { first, _ in first }
        )
        for variantID in order {
            let quantity = quantitiesByVariantID[variantID] ?? 0
            guard let card = cardsByVariantID[variantID] else {
                unknown.append(DeckExportRow(
                    quantity: quantity, name: variantID, setCode: "",
                    collectorNumber: "", section: .unknown,
                    status: .unknown, variantID: variantID
                ))
                continue
            }
            let abbreviation = card.setAbbreviation.isEmpty
                ? card.setCode.uppercased() : card.setAbbreviation.uppercased()
            let section = BuildDeckFromResolvedImportUseCase.section(for: card.cardType)
                ?? sectionByVariantID[variantID] ?? .unknown
            let row = DeckExportRow(
                quantity: quantity, name: card.name, setCode: abbreviation,
                collectorNumber: card.collectorNumber.numerator,
                section: section,
                status: section == .unknown ? .unknown : .resolved,
                variantID: variantID
            )
            if row.status == .resolved {
                resolved.append(row)
            } else {
                unknown.append(row)
            }
        }
        let unresolved = DeckImportLine.mergingDuplicates(deck.unresolvedImportLines).map { line in
            DeckExportRow(
                quantity: line.quantity, name: line.name, setCode: line.setCode,
                collectorNumber: line.collectorNumber, section: .unknown,
                status: .unresolved, variantID: nil
            )
        }
        let sectionOrder: [DeckSection: Int] = [.pokemon: 0, .trainer: 1, .energy: 2, .unknown: 3]
        resolved.sort {
            (sectionOrder[$0.section] ?? 3, $0.name.normalizedForSearch)
                < (sectionOrder[$1.section] ?? 3, $1.name.normalizedForSearch)
        }
        return resolved + unresolved + unknown.sorted { $0.name < $1.name }
    }
}
