import Foundation

/// One manual edit to a deck's card list (deck builder, slice 3.3).
public enum DeckCardEdit: Sendable, Hashable {
    /// Add one copy of a catalog card. An existing row for the same printing
    /// (`variantID`) is incremented instead of creating a duplicate row.
    case add(card: PokemonCard)
    /// Set the quantity of an existing row. Zero or less removes the row.
    case setQuantity(variantID: PokemonCard.ID, quantity: Int)
    /// Remove an existing row entirely.
    case remove(variantID: PokemonCard.ID)
}

/// Outcome of a `DeckCardEdit`. The deck is only mutated in `.updated`;
/// every other case leaves the input deck untouched.
public enum DeckEditResult: Sendable, Hashable {
    case updated(Deck)
    case unsupportedCatalog(variantID: PokemonCard.ID)
    /// The edit would exceed the copy limit for this `deckLimitID`
    /// (copies are summed across equivalent printings).
    case copyLimitReached(deckLimitID: String, maximum: Int)
    /// The edited printing is not in the deck. Not an error: the UI may
    /// race a removal, so this is a no-op rather than a crash.
    case cardNotInDeck(variantID: PokemonCard.ID)
}

/// Manual deck editing: add/remove cards and update quantities inline,
/// enforcing the same copy rules as `ValidateDeckUseCase` by delegating
/// the limit itself to `ResolveDeckCopyLimitUseCase` (basic Energy is
/// unlimited, everything else is capped, summed by `deckLimitID`).
///
/// Pure logic in `execute(deck:edit:catalog:)`; the async overload also
/// persists the updated deck through `DeckRepository.save` (upsert),
/// following the `UpdateDeckNoteUseCase` repository-as-parameter pattern.
/// Nothing is saved when the edit is rejected.
public struct EditDeckCardsUseCase: Sendable {
    private let resolveDeckCopyLimitUseCase: ResolveDeckCopyLimitUseCase
    private let languagePolicy: DeckLanguagePolicy

    public init(
        resolveDeckCopyLimitUseCase: ResolveDeckCopyLimitUseCase = ResolveDeckCopyLimitUseCase(),
        languagePolicy: DeckLanguagePolicy = .europe
    ) {
        self.resolveDeckCopyLimitUseCase = resolveDeckCopyLimitUseCase
        self.languagePolicy = languagePolicy
    }

    public func execute(
        deck: Deck,
        edit: DeckCardEdit,
        catalog: [PokemonCard]
    ) -> DeckEditResult {
        switch edit {
        case let .add(card):
            return add(card: card, to: deck)
        case let .setQuantity(variantID, quantity):
            return setQuantity(quantity, ofVariantID: variantID, in: deck, catalog: catalog)
        case let .remove(variantID):
            return remove(variantID: variantID, from: deck)
        }
    }

    /// Applies the edit and, only when it succeeds, persists the result.
    /// A throwing save propagates and the caller's deck stays unchanged.
    public func execute(
        deck: Deck,
        edit: DeckCardEdit,
        catalog: [PokemonCard],
        repository: DeckRepository
    ) async throws -> DeckEditResult {
        let result = execute(deck: deck, edit: edit, catalog: catalog)
        if case let .updated(updatedDeck) = result {
            try await repository.replace(updatedDeck, expected: deck)
        }
        return result
    }

    // MARK: - Queries for the UI

    /// Total copies in the deck summed across printings sharing `deckLimitID`.
    public func copiesInDeck(_ deck: Deck, deckLimitID: String) -> Int {
        Int.saturatedSum(
            deck.cards.lazy.filter { $0.deckLimitID == deckLimitID }.map { max(0, $0.quantity) }
        )
    }

    /// Whether one more copy of `card` fits under its copy limit.
    public func canAddCopy(of card: PokemonCard, to deck: Deck) -> Bool {
        guard languagePolicy.allows(card.language) else { return false }
        switch resolveDeckCopyLimitUseCase.execute(card: card) {
        case .unlimited:
            return true
        case let .maximum(maximum):
            return copiesInDeck(deck, deckLimitID: card.identity.deckLimitID) < maximum
        }
    }

    /// Whether an existing row can be incremented by one. When the printing
    /// is missing from the catalog its energy kind is unknown, so the
    /// conservative standard maximum applies.
    public func canIncrement(
        _ deckCard: DeckCard,
        in deck: Deck,
        catalog: [PokemonCard]
    ) -> Bool {
        guard let card = catalog.first(where: { $0.id == deckCard.variantID }) else {
            return copiesInDeck(deck, deckLimitID: deckCard.deckLimitID) < Self.defaultMaximum
        }
        return canAddCopy(of: card, to: deck)
    }

    // MARK: - Edits

    private static let defaultMaximum = 4

    private func add(card: PokemonCard, to deck: Deck) -> DeckEditResult {
        guard languagePolicy.allows(card.language) else { return .unsupportedCatalog(variantID: card.id) }
        guard canAddCopy(of: card, to: deck) else {
            return .copyLimitReached(
                deckLimitID: card.identity.deckLimitID,
                maximum: maximumCopies(of: card)
            )
        }
        var updatedDeck = deck
        if let index = updatedDeck.cards.firstIndex(where: { $0.variantID == card.id }) {
            updatedDeck.cards[index].quantity = updatedDeck.cards[index].quantity.saturatedAdding(1)
        } else {
            updatedDeck.cards.append(
                DeckCard(
                    variantID: card.id,
                    functionalCardID: card.identity.functionalCardID,
                    deckLimitID: card.identity.deckLimitID,
                    section: section(for: card.cardType),
                    quantity: 1
                )
            )
        }
        return .updated(updatedDeck)
    }

    private func setQuantity(
        _ quantity: Int,
        ofVariantID variantID: PokemonCard.ID,
        in deck: Deck,
        catalog: [PokemonCard]
    ) -> DeckEditResult {
        guard let index = deck.cards.firstIndex(where: { $0.variantID == variantID }) else {
            return .cardNotInDeck(variantID: variantID)
        }
        let deckCard = deck.cards[index]
        guard quantity > 0 else {
            return remove(variantID: variantID, from: deck)
        }
        if quantity > deckCard.quantity {
            if let card = catalog.first(where: { $0.id == variantID }), !languagePolicy.allows(card.language) {
                return .unsupportedCatalog(variantID: variantID)
            }
            let maximum = maximumCopies(of: deckCard, catalog: catalog)
            // Recompute the replacement total directly. A malformed
            // imported negative row must not cancel the new copies or
            // distort the sum through saturated subtraction.
            let otherCopies = Int.saturatedSum(deck.cards.indices.lazy
                .filter { $0 != index && deck.cards[$0].deckLimitID == deckCard.deckLimitID }
                .map { max(0, deck.cards[$0].quantity) })
            if let maximum, otherCopies.saturatedAdding(quantity) > maximum {
                return .copyLimitReached(deckLimitID: deckCard.deckLimitID, maximum: maximum)
            }
        }
        var updatedDeck = deck
        updatedDeck.cards[index].quantity = quantity
        return .updated(updatedDeck)
    }

    private func remove(variantID: PokemonCard.ID, from deck: Deck) -> DeckEditResult {
        guard deck.cards.contains(where: { $0.variantID == variantID }) else {
            return .cardNotInDeck(variantID: variantID)
        }
        var updatedDeck = deck
        updatedDeck.cards.removeAll { $0.variantID == variantID }
        return .updated(updatedDeck)
    }

    // MARK: - Helpers

    private func maximumCopies(of card: PokemonCard) -> Int {
        switch resolveDeckCopyLimitUseCase.execute(card: card) {
        case .unlimited: Int.max
        case let .maximum(maximum): maximum
        }
    }

    /// `nil` means unlimited (basic Energy). A printing missing from the
    /// catalog falls back to the standard maximum: without the card we
    /// cannot prove it is basic Energy.
    private func maximumCopies(of deckCard: DeckCard, catalog: [PokemonCard]) -> Int? {
        guard let card = catalog.first(where: { $0.id == deckCard.variantID }) else {
            return Self.defaultMaximum
        }
        switch resolveDeckCopyLimitUseCase.execute(card: card) {
        case .unlimited: return nil
        case let .maximum(maximum): return maximum
        }
    }

    private func section(for cardType: CardType) -> DeckSection {
        switch cardType {
        case .pokemon: .pokemon
        case .trainer: .trainer
        case .energy: .energy
        case .unknown: .unknown
        }
    }
}
