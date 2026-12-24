import Foundation

/// TCGL defines reprint families; a complete mechanics comparison is the fallback
/// when at least one card has no provider family. Distinct known families never merge.
enum CardReprintEquivalence {
    static func matches(_ card: PokemonCard, _ other: PokemonCard) -> Bool {
        guard card.cardType == other.cardType, card.language == other.language,
              card.ruleIdentity == other.ruleIdentity else { return false }
        if let sourceID = card.identity.archetypeID, let targetID = other.identity.archetypeID {
            return sourceID == targetID
        }
        let sameCanonicalName = card.identity.deckLimitID == other.identity.deckLimitID
        switch card.cardType {
        case .pokemon:
            return PokemonReprintEquivalence.matches(card, other)
        case .trainer:
            guard let subtype = card.trainerDetails?.subtype, subtype != .unknown,
                  subtype == other.trainerDetails?.subtype else { return false }
            guard sameCanonicalName || (subtype == .supporter && supporterName(for: card) == supporterName(for: other))
            else { return false }
        case .energy:
            guard sameCanonicalName, card.energyDetails?.kind == .special, other.energyDetails?.kind == .special else {
                return false
            }
        default:
            return false
        }
        guard let effect = verifiedEffects(of: card) else { return false }
        return effect == verifiedEffects(of: other)
    }

    /// Some providers append a character subtitle to a Supporter's name.
    /// This only locates candidates; a complete identical effect remains required.
    static func supporterName(for card: PokemonCard) -> String {
        guard card.name.hasSuffix(")"), let subtitle = card.name.range(of: " (", options: .backwards),
              subtitle.lowerBound != card.name.startIndex else { return card.name }
        return String(card.name[..<subtitle.lowerBound])
    }

    private static func verifiedEffects(of card: PokemonCard) -> [String]? {
        let effects = card.rules.compactMap { rule -> String? in
            guard case let .textBox(box) = rule, box.kind == "effect",
                  let text = box.text else { return nil }
            let normalized = text.normalizedForSearch.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return normalized.isEmpty ? nil : normalized
        }
        guard !effects.isEmpty, effects.count == card.rules.count else { return nil }
        return effects.sorted()
    }

    static func lookupKeys(for card: PokemonCard) -> [LookupKey] {
        let local = LookupKey(language: card.language, kind: .deckLimit(card.identity.deckLimitID))
        guard let archetype = card.identity.archetypeID else { return [local] }
        return [local, LookupKey(language: card.language, kind: .archetype(archetype))]
    }

    struct LookupKey: Hashable, Sendable {
        enum Kind: Hashable, Sendable {
            case deckLimit(String)
            case archetype(String)
        }

        let language: CardLanguage
        let kind: Kind
    }
}
