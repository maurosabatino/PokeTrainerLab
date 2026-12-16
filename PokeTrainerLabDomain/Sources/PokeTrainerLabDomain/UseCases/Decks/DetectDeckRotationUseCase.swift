import Foundation

/// Identifies cards in a deck that have rotated out of (or are rotating out of)
/// the requested format. Pure logic over `DeckFormat.standardLegalMarks`.
///
/// `rotatingSoonMarks` lets the app flag the about-to-rotate set without
/// hard-coding it inside the domain — the data layer or UI passes in the
/// announced "next rotation" set of marks.
public struct DetectDeckRotationUseCase: Sendable {
    private let resolveCardFormatLegalityUseCase: ResolveCardFormatLegalityUseCase

    public init(
        resolveCardFormatLegalityUseCase: ResolveCardFormatLegalityUseCase = ResolveCardFormatLegalityUseCase()
    ) {
        self.resolveCardFormatLegalityUseCase = resolveCardFormatLegalityUseCase
    }

    public func execute(
        deck: Deck,
        cardsByVariantID: [String: PokemonCard],
        format: DeckFormat = .standard,
        rotatingSoonMarks: Set<String> = [],
        catalog: [PokemonCard] = []
    ) -> DeckRotationReport {
        guard format == .standard else {
            return DeckRotationReport(deckID: deck.id, alerts: [])
        }
        let survivingPrintings = Set(catalog.lazy.filter { card in
            guard let mark = card.regulationMark, !rotatingSoonMarks.contains(mark) else { return false }
            return resolveCardFormatLegalityUseCase.execute(card: card, format: .standard)
        }.map { $0.identity.functionalCardID })
        var seenRotatedDeckLimitIDs: Set<String> = []
        var seenUpcomingVariantIDs: Set<PokemonCard.ID> = []
        var alerts: [CardRotationAlert] = []
        for deckCard in deck.cards {
            guard let card = cardsByVariantID[deckCard.variantID] else { continue }
            // Basic Energy is exempt from rotation as a hard rule; the
            // shared legality check already covers it.
            if card.energyDetails?.kind == .basic { continue }

            let mark = card.regulationMark ?? ""
            if resolveCardFormatLegalityUseCase.execute(card: card, format: format) {
                if rotatingSoonMarks.contains(mark),
                   !survivingPrintings.contains(card.identity.functionalCardID),
                   seenUpcomingVariantIDs.insert(deckCard.variantID).inserted {
                    alerts.append(CardRotationAlert(
                        deckID: deck.id,
                        variantID: deckCard.variantID,
                        deckLimitID: card.identity.deckLimitID,
                        cardName: card.name,
                        regulationMark: card.regulationMark,
                        severity: .rotatingSoon
                    ))
                }
            } else if seenRotatedDeckLimitIDs.insert(card.identity.deckLimitID).inserted {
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
