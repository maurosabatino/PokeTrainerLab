import Foundation

/// Prefer the actual Pokémon whose name the player used for the deck.
enum DeckArtworkNameMatch {
    nonisolated static func matches(_ cardName: String, in deckName: String) -> Bool {
        let card = words(cardName)
        guard !card.isEmpty else { return false }
        let deck = words(deckName)
        return (" " + deck + " ").contains(" " + card + " ")
    }

    private nonisolated static func words(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }
}
