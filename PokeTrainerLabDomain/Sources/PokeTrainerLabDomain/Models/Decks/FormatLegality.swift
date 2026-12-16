import Foundation

/// Tri-state format legality of one printing. `unknown` is a real outcome,
/// not a soft `illegal`: a pre-regulation-mark printing may still be legal
/// through a reprint, and the printing alone cannot prove it either way.
public enum CardFormatLegality: String, Sendable, Hashable, Codable, CaseIterable {
    case legal
    case illegal
    case unknown
}

/// Cards banned in a competitive format, matched by deck-limit identity
/// when known, otherwise by normalised card name plus optional set
/// abbreviation (a ban usually targets one printing, not every card that
/// shares the name).
///
/// The repository carries no verified ban-list source today, so the
/// shipped lists are empty and legality stays regulation-mark/era based.
/// Inject a populated list once a maintained source exists; do not
/// hard-code bans from memory.
public struct FormatBanList: Sendable, Hashable, Codable {
    public struct Entry: Sendable, Hashable, Codable {
        public let cardName: String
        public let setAbbreviation: String?
        public let deckLimitID: String?

        public init(cardName: String, setAbbreviation: String? = nil, deckLimitID: String? = nil) {
            self.cardName = cardName
            self.setAbbreviation = setAbbreviation
            self.deckLimitID = deckLimitID
        }
    }

    public let entries: [Entry]

    public init(entries: [Entry] = []) {
        self.entries = entries
    }

    public static let empty = FormatBanList()

    public func contains(card: PokemonCard) -> Bool {
        entries.contains { entry in
            if let deckLimitID = entry.deckLimitID {
                return deckLimitID == card.identity.deckLimitID
            }
            guard entry.cardName.normalizedForSearch == card.name.normalizedForSearch else {
                return false
            }
            guard let setAbbreviation = entry.setAbbreviation else { return true }
            return setAbbreviation.uppercased() == card.setAbbreviation.uppercased()
        }
    }
}
