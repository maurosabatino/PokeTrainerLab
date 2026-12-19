import Foundation

/// Top-level deck validation. Returns the union of all issues — empty list
/// means the deck is fully legal in the requested format. Pure logic: no IO.
public struct ValidateDeckUseCase: Sendable {
    public static let expectedTotalCards = 60
    public static let aceSpecMaximum = 1
    public static let radiantMaximum = 1

    private let resolveDeckCopyLimitUseCase: ResolveDeckCopyLimitUseCase
    private let resolveCardFormatLegalityUseCase: ResolveCardFormatLegalityUseCase
    private let banLists: FormatBanLists

    public init(
        resolveDeckCopyLimitUseCase: ResolveDeckCopyLimitUseCase = ResolveDeckCopyLimitUseCase(),
        resolveCardFormatLegalityUseCase: ResolveCardFormatLegalityUseCase = ResolveCardFormatLegalityUseCase(),
        banLists: FormatBanLists = .empty
    ) {
        self.resolveDeckCopyLimitUseCase = resolveDeckCopyLimitUseCase
        self.resolveCardFormatLegalityUseCase = resolveCardFormatLegalityUseCase
        self.banLists = banLists
    }

    public func execute(
        deck: Deck,
        catalog: [PokemonCard],
        format: DeckFormat = .standard
    ) -> [DeckValidationIssue] {
        let cardsByVariantID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var issues: [DeckValidationIssue] = []
        validateTotalCards(deck: deck, issues: &issues)
        validateResolvedVariants(deck: deck, cardsByVariantID: cardsByVariantID, issues: &issues)
        validateCopyLimits(deck: deck, cardsByVariantID: cardsByVariantID, issues: &issues)
        validateAceSpecLimit(deck: deck, cardsByVariantID: cardsByVariantID, issues: &issues)
        validateRadiantLimit(deck: deck, cardsByVariantID: cardsByVariantID, issues: &issues)
        validateFormat(deck: deck, format: format, cardsByVariantID: cardsByVariantID, issues: &issues)
        return issues
    }

    // MARK: - Validators

    private func validateTotalCards(deck: Deck, issues: inout [DeckValidationIssue]) {
        guard deck.totalCardsCount != Self.expectedTotalCards else { return }
        issues.append(.invalidTotalCards(current: deck.totalCardsCount, expected: Self.expectedTotalCards))
    }

    private func validateResolvedVariants(
        deck: Deck,
        cardsByVariantID: [PokemonCard.ID: PokemonCard],
        issues: inout [DeckValidationIssue]
    ) {
        for deckCard in deck.cards where cardsByVariantID[deckCard.variantID] == nil {
            issues.append(.unresolvedVariant(variantID: deckCard.variantID))
        }
    }

    private func validateCopyLimits(
        deck: Deck,
        cardsByVariantID: [PokemonCard.ID: PokemonCard],
        issues: inout [DeckValidationIssue]
    ) {
        let groupedCards = Dictionary(grouping: deck.cards, by: \.deckLimitID)
        for (deckLimitID, deckCards) in groupedCards {
            let quantity = Int.saturatedSum(deckCards.map(\.quantity))
            guard let representativeCard = deckCards.compactMap { cardsByVariantID[$0.variantID] }.first else {
                continue
            }
            switch resolveDeckCopyLimitUseCase.execute(card: representativeCard) {
            case .unlimited:
                continue
            case let .maximum(maximum) where quantity > maximum:
                issues.append(.tooManyCopies(deckLimitID: deckLimitID, quantity: quantity, maximum: maximum))
            case .maximum:
                continue
            }
        }
    }

    private func validateAceSpecLimit(
        deck: Deck,
        cardsByVariantID: [PokemonCard.ID: PokemonCard],
        issues: inout [DeckValidationIssue]
    ) {
        let quantity = deck.cards.reduce(0) { partial, deckCard in
            guard let card = cardsByVariantID[deckCard.variantID], card.ruleIdentity.contains(.aceSpec) else {
                return partial
            }
            return partial.saturatedAdding(deckCard.quantity)
        }
        if quantity > Self.aceSpecMaximum {
            issues.append(.tooManyAceSpec(quantity: quantity, maximum: Self.aceSpecMaximum))
        }
    }

    private func validateRadiantLimit(
        deck: Deck,
        cardsByVariantID: [PokemonCard.ID: PokemonCard],
        issues: inout [DeckValidationIssue]
    ) {
        let quantity = deck.cards.reduce(0) { partial, deckCard in
            guard let card = cardsByVariantID[deckCard.variantID], card.ruleIdentity.contains(.radiant) else {
                return partial
            }
            return partial.saturatedAdding(deckCard.quantity)
        }
        if quantity > Self.radiantMaximum {
            issues.append(.tooManyRadiant(quantity: quantity, maximum: Self.radiantMaximum))
        }
    }

    private func validateFormat(
        deck: Deck,
        format: DeckFormat,
        cardsByVariantID: [PokemonCard.ID: PokemonCard],
        issues: inout [DeckValidationIssue]
    ) {
        // Standard and Expanded are both enforced; Unlimited never flags.
        // Expanded flags only proven-illegal cards (pre-Black & White sets,
        // banned cards), while Standard also flags unmarked printings —
        // see `ResolveCardFormatLegalityUseCase.isFlaggedInDeckValidation`.
        guard format != .unlimited else { return }
        var reportedDeckLimitIDs: Set<String> = []
        for deckCard in deck.cards {
            guard let card = cardsByVariantID[deckCard.variantID],
                  !reportedDeckLimitIDs.contains(card.identity.deckLimitID)
            else { continue }
            let flagged = resolveCardFormatLegalityUseCase.isFlaggedInDeckValidation(
                card: card, format: format, banList: banLists.banList(for: format)
            )
            if flagged {
                reportedDeckLimitIDs.insert(card.identity.deckLimitID)
                issues.append(.illegalInFormat(cardName: card.name, regulationMark: card.regulationMark))
            }
        }
    }
}
