import Foundation

struct ResolveDeckCopyLimitUseCase {
    func execute(card: PokemonCard) -> DeckCopyLimit {
        if card.energyDetails?.kind == .basic {
            return .unlimited
        }

        return .maximum(4)
    }
}
