import PokeTrainerLabDomain
import SwiftUI

private struct DecklistURLFetcherKey: EnvironmentKey {
    static let defaultValue: (any DecklistURLFetcher)? = nil
}

extension EnvironmentValues {
    var decklistURLFetcher: (any DecklistURLFetcher)? {
        get { self[DecklistURLFetcherKey.self] }
        set { self[DecklistURLFetcherKey.self] = newValue }
    }
}
