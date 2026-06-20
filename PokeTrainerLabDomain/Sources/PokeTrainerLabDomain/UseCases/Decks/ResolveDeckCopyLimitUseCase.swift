import Foundation

/// Determines how many copies of a card may appear in a deck.
/// Basic Energy: unlimited. Everything else: 4 (Standard / Expanded base rule).
public struct ResolveDeckCopyLimitUseCase: Sendable {
    public init() {}

    public func execute(card: PokemonCard) -> DeckCopyLimit {
        if card.energyDetails?.kind == .basic {
            return .unlimited
        }
        return .maximum(4)
    }
}
