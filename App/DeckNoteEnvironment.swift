import PokeTrainerLabDomain
import SwiftUI

private struct DeckNoteRepositoryKey: EnvironmentKey {
    static let defaultValue: (any DeckNoteRepository)? = nil
}

extension EnvironmentValues {
    var deckNoteRepository: (any DeckNoteRepository)? {
        get { self[DeckNoteRepositoryKey.self] }
        set { self[DeckNoteRepositoryKey.self] = newValue }
    }
}
