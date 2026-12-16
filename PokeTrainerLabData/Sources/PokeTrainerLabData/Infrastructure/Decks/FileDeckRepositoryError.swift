import PokeTrainerLabDomain

import Foundation

public enum FileDeckRepositoryError: Error {
    case unsupportedVersion(Int)
    case deckNotFound(Deck.ID)
}
