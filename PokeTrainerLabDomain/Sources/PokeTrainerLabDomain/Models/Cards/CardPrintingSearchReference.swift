import Foundation

/// User-facing collector reference, e.g. PAR 183 or SVP-044.
/// A recognized set is matched exactly; collector numbers use the same
/// normalizer as deck imports and never match by substring.
public struct CardPrintingSearchReference: Sendable, Equatable {
    public let set: String
    public let number: String

    public init?(_ query: String) {
        let cleaned = query.normalizedForSearch
            .replacingOccurrences(of: "·", with: " ")
        let tokens = cleaned.split(whereSeparator: \.isWhitespace)
        let pair: (String, String)
        if tokens.count == 2 {
            pair = (String(tokens[0]), String(tokens[1]))
        } else if tokens.count == 1, let split = cleaned.lastIndex(of: "-") {
            pair = (String(cleaned[..<split]), String(cleaned[cleaned.index(after: split)...]))
        } else { return nil }

        let set = pair.0.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = DeckImportReferenceNormalizer.normalizedCollectorNumber(pair.1)
        guard !set.isEmpty, set.contains(where: \.isLetter),
              set.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }),
              number.contains(where: \.isNumber),
              number.allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
        self.set = set
        self.number = number
    }

    public func matchesSet(code: String, abbreviation: String) -> Bool {
        code.normalizedForSearch == set || abbreviation.normalizedForSearch == set
    }

    public func matches(code: String, abbreviation: String, collectorNumber: CollectorNumber) -> Bool {
        matchesSet(code: code, abbreviation: abbreviation)
            && DeckImportReferenceNormalizer.normalizedCollectorNumber(collectorNumber.numerator) == number
    }

    public func matches(_ card: PokemonCard) -> Bool {
        matches(code: card.setCode, abbreviation: card.setAbbreviation, collectorNumber: card.collectorNumber)
    }

    public func matches(_ card: CardSummary) -> Bool {
        matches(code: card.setCode, abbreviation: card.setAbbreviation, collectorNumber: card.collectorNumber)
    }
}
