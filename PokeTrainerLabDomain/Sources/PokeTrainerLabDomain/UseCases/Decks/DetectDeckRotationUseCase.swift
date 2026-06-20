import Foundation

/// Identifies cards in a deck that have rotated out of (or are rotating out of)
/// the requested format. Pure logic over `DeckFormat.standardLegalMarks`.
///
/// `rotatingSoonMarks` lets the app flag the about-to-rotate set without
/// hard-coding it inside the domain — the data layer or UI passes in the
/// announced "next rotation" set of marks.
public struct DetectDeckRotationUseCase: Sendable {
    public init() {}

    public func execute(
        deck: Deck,
        cardsByVariantID: [String: PokemonCard],
        format: DeckFormat = .standard,
        rotatingSoonMarks: Set<String> = []
    ) -> DeckRotationReport {
        guard format == .standard else {
            return DeckRotationReport(deckID: deck.id, alerts: [])
        }
        var seenDeckLimitIDs: Set<String> = []
        var alerts: [CardRotationAlert] = []
        for deckCard in deck.cards {
            guard let card = cardsByVariantID[deckCard.variantID],
                  !seenDeckLimitIDs.contains(card.identity.deckLimitID)
            else { continue }
            // Basic Energy is exempt from rotation as a hard rule.
            if card.energyDetails?.kind == .basic { continue }

            let mark = card.regulationMark ?? ""
            if DeckFormat.standardLegalMarks.contains(mark) {
                if rotatingSoonMarks.contains(mark) {
                    seenDeckLimitIDs.insert(card.identity.deckLimitID)
                    alerts.append(CardRotationAlert(
                        deckID: deck.id,
                        variantID: deckCard.variantID,
                        deckLimitID: card.identity.deckLimitID,
                        cardName: card.name,
                        regulationMark: card.regulationMark,
                        severity: .rotatingSoon
                    ))
                }
            } else {
                seenDeckLimitIDs.insert(card.identity.deckLimitID)
                alerts.append(CardRotationAlert(
                    deckID: deck.id,
                    variantID: deckCard.variantID,
                    deckLimitID: card.identity.deckLimitID,
                    cardName: card.name,
                    regulationMark: card.regulationMark,
                    severity: .rotated
                ))
            }
        }
        return DeckRotationReport(deckID: deck.id, alerts: alerts)
    }
}
