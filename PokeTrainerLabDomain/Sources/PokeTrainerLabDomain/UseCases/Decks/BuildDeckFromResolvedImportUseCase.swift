import Foundation

/// Materialises a `Deck` from resolved import lines. Unresolved lines
/// are preserved as `Deck.unresolvedImportLines` so the UI can prompt
/// the user to fix them without losing context.
///
/// The section of a resolved card comes from the catalog `cardType`,
/// never from the imported header: a Trainer listed under `Pokémon:`
/// (or before any header, section `.unknown`) still lands in the
/// Trainer section. Only a catalog card of unknown type falls back to
/// the imported section. Duplicate printings merge into one deck card.
public struct BuildDeckFromResolvedImportUseCase: Sendable {
    public init() {}

    public func execute(
        name: String,
        resolvedLines: [DeckResolvedImportLine],
        unresolvedLines: [DeckImportLine] = []
    ) -> Deck {
        var unresolvedLines = unresolvedLines
        var order: [String] = []
        var cardsByVariantID: [String: DeckCard] = [:]
        for resolvedLine in resolvedLines {
            let card = resolvedLine.card
            guard card.language.isInternationalDeckLanguage else {
                unresolvedLines.append(resolvedLine.importLine)
                continue
            }
            let section = Self.section(for: card.cardType) ?? resolvedLine.importLine.section
            if let existing = cardsByVariantID[card.id] {
                cardsByVariantID[card.id] = DeckCard(
                    id: existing.id,
                    variantID: existing.variantID,
                    functionalCardID: existing.functionalCardID,
                    deckLimitID: existing.deckLimitID,
                    section: existing.section == .unknown ? section : existing.section,
                    quantity: existing.quantity.saturatedAdding(resolvedLine.importLine.quantity)
                )
            } else {
                order.append(card.id)
                cardsByVariantID[card.id] = DeckCard(
                    variantID: card.id,
                    functionalCardID: card.identity.functionalCardID,
                    deckLimitID: card.identity.deckLimitID,
                    section: section,
                    quantity: resolvedLine.importLine.quantity
                )
            }
        }
        return Deck(
            name: name,
            cards: order.compactMap { cardsByVariantID[$0] },
            unresolvedImportLines: DeckImportLine.mergingDuplicates(unresolvedLines)
        )
    }

    static func section(for cardType: CardType) -> DeckSection? {
        switch cardType {
        case .pokemon: .pokemon
        case .trainer: .trainer
        case .energy: .energy
        case .unknown: nil
        }
    }
}
