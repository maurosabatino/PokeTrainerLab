import Foundation

struct ValidateDeckUseCase {
    private let resolveDeckCopyLimitUseCase: ResolveDeckCopyLimitUseCase

    init(
        resolveDeckCopyLimitUseCase: ResolveDeckCopyLimitUseCase = ResolveDeckCopyLimitUseCase()
    ) {
        self.resolveDeckCopyLimitUseCase = resolveDeckCopyLimitUseCase
    }

    func execute(
        deck: Deck,
        catalog: [PokemonCard],
        format: DeckFormat = .standard
    ) -> [DeckValidationIssue] {
        let cardsByVariantID = Dictionary(
            uniqueKeysWithValues: catalog.map { card in
                (
                    card.id,
                    card
                )
            }
        )

        var issues: [DeckValidationIssue] = []

        validateTotalCards(
            deck: deck,
            issues: &issues
        )

        validateResolvedVariants(
            deck: deck,
            cardsByVariantID: cardsByVariantID,
            issues: &issues
        )

        validateCopyLimits(
            deck: deck,
            cardsByVariantID: cardsByVariantID,
            issues: &issues
        )

        validateAceSpecLimit(
            deck: deck,
            cardsByVariantID: cardsByVariantID,
            issues: &issues
        )

        validateRadiantLimit(
            deck: deck,
            cardsByVariantID: cardsByVariantID,
            issues: &issues
        )

        validateFormat(
            deck: deck,
            format: format,
            cardsByVariantID: cardsByVariantID,
            issues: &issues
        )

        return issues
    }

    private func validateTotalCards(
        deck: Deck,
        issues: inout [DeckValidationIssue]
    ) {
        let expectedCardsCount = 60

        guard deck.totalCardsCount != expectedCardsCount else {
            return
        }

        issues.append(
            .invalidTotalCards(
                current: deck.totalCardsCount,
                expected: expectedCardsCount
            )
        )
    }

    private func validateResolvedVariants(
        deck: Deck,
        cardsByVariantID: [PokemonCard.ID: PokemonCard],
        issues: inout [DeckValidationIssue]
    ) {
        for deckCard in deck.cards {
            guard cardsByVariantID[deckCard.variantID] == nil else {
                continue
            }

            issues.append(
                .unresolvedVariant(
                    variantID: deckCard.variantID
                )
            )
        }
    }

    private func validateCopyLimits(
        deck: Deck,
        cardsByVariantID: [PokemonCard.ID: PokemonCard],
        issues: inout [DeckValidationIssue]
    ) {
        let groupedCards = Dictionary(grouping: deck.cards, by: \.deckLimitID)

        for (deckLimitID, deckCards) in groupedCards {
            let quantity = deckCards.reduce(0) { partialResult, deckCard in
                partialResult + deckCard.quantity
            }

            let representativeCard = deckCards
                .compactMap { cardsByVariantID[$0.variantID] }
                .first

            guard let representativeCard else {
                continue
            }

            switch resolveDeckCopyLimitUseCase.execute(card: representativeCard) {
            case .unlimited:
                continue

            case let .maximum(maximum):
                guard quantity > maximum else {
                    continue
                }

                issues.append(
                    .tooManyCopies(
                        deckLimitID: deckLimitID,
                        quantity: quantity,
                        maximum: maximum
                    )
                )
            }
        }
    }

    private func validateAceSpecLimit(
        deck: Deck,
        cardsByVariantID: [PokemonCard.ID: PokemonCard],
        issues: inout [DeckValidationIssue]
    ) {
        let quantity = deck.cards.reduce(0) { partialResult, deckCard in
            guard let card = cardsByVariantID[deckCard.variantID],
                  card.ruleIdentity.contains(.aceSpec)
            else {
                return partialResult
            }

            return partialResult + deckCard.quantity
        }

        guard quantity > 1 else {
            return
        }

        issues.append(
            .tooManyAceSpec(
                quantity: quantity,
                maximum: 1
            )
        )
    }

    private func validateRadiantLimit(
        deck: Deck,
        cardsByVariantID: [PokemonCard.ID: PokemonCard],
        issues: inout [DeckValidationIssue]
    ) {
        let quantity = deck.cards.reduce(0) { partialResult, deckCard in
            guard let card = cardsByVariantID[deckCard.variantID],
                  card.ruleIdentity.contains(.radiant)
            else {
                return partialResult
            }

            return partialResult + deckCard.quantity
        }

        guard quantity > 1 else {
            return
        }

        issues.append(
            .tooManyRadiant(
                quantity: quantity,
                maximum: 1
            )
        )
    }

    private func validateFormat(
        deck: Deck,
        format: DeckFormat,
        cardsByVariantID: [PokemonCard.ID: PokemonCard],
        issues: inout [DeckValidationIssue]
    ) {
        guard format == .standard else { return }

        var reportedDeckLimitIDs: Set<String> = []

        for deckCard in deck.cards {
            guard let card = cardsByVariantID[deckCard.variantID],
                  !reportedDeckLimitIDs.contains(card.identity.deckLimitID)
            else { continue }

            if card.energyDetails?.kind == .basic { continue }

            if !DeckFormat.standardLegalMarks.contains(card.regulationMark ?? "") {
                reportedDeckLimitIDs.insert(card.identity.deckLimitID)
                issues.append(.illegalInFormat(cardName: card.name, regulationMark: card.regulationMark))
            }
        }
    }
}
