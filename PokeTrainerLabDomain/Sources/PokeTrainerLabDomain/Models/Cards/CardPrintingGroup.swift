import Foundation

/// A numbered printing (artwork/edition), rather than a physical finish.
/// The deck identity is included to avoid conflating unrelated entries
/// sharing a collector number. Language is part of the catalog identity.
public struct CardPrintingIdentity: Hashable, Sendable {
    public let language: CardLanguage
    public let setCode: String
    public let collectorNumber: String
    public let deckLimitID: String
    public let cardType: CardType
    private let unnumberedID: String?

    public init(card: PokemonCard) {
        self.init(summary: CardSummary(card: card))
    }

    public init(summary: CardSummary) {
        language = summary.language
        setCode = summary.setCode
        collectorNumber = summary.collectorNumber.numerator
        deckLimitID = summary.identity.deckLimitID
        cardType = summary.cardType
        unnumberedID = collectorNumber.isEmpty ? summary.id : nil
    }
}

/// A browsing projection, never a new ownership identity: each original
/// variant remains a separately selectable, collectible physical record.
public struct CardPrintingGroup: Identifiable, Hashable, Sendable {
    public let id: CardPrintingIdentity
    public let variants: [PokemonCard]

    private init(id: CardPrintingIdentity, variants: [PokemonCard]) {
        self.id = id
        self.variants = variants
    }

    /// Prefer the regular/ordinary holo, not an arbitrary special finish.
    public var representativeCard: PokemonCard {
        variants[0]
    }

    public static func grouped(_ cards: [PokemonCard]) -> [Self] {
        var order: [CardPrintingIdentity] = []
        var byPrinting: [CardPrintingIdentity: [PokemonCard]] = [:]
        var seen: [CardPrintingIdentity: Set<String>] = [:]
        for card in cards {
            let key = CardPrintingIdentity(card: card)
            guard seen[key, default: []].insert(card.identity.variantID).inserted else { continue }
            if byPrinting[key] == nil {
                order.append(key)
            }
            byPrinting[key, default: []].append(card)
        }
        // Preserve the caller's printing ordering; finish order is stable
        // and independent of which specific variant opened the detail.
        return order.compactMap { key in
            guard let variants = byPrinting[key], !variants.isEmpty else { return nil }
            return Self(id: key, variants: variants.sorted(by: Self.variantOrder))
        }
    }

    private static func variantOrder(_ lhs: PokemonCard, _ rhs: PokemonCard) -> Bool {
        let left = representativeRank(lhs), right = representativeRank(rhs)
        if left != right {
            return left < right
        }
        let leftPriority = lhs.foil?.sortPriority ?? 0, rightPriority = rhs.foil?.sortPriority ?? 0
        if leftPriority != rightPriority {
            return leftPriority < rightPriority
        }
        return lhs.identity.variantID < rhs.identity.variantID
    }

    private static func representativeRank(_ card: PokemonCard) -> Int {
        let finish = card.foil?.normalizedType
        if finish == nil || ["normal", "regular", "non-foil"].contains(finish ?? "") {
            return 0
        }
        if ["holo", "holofoil", "holo-foil", "holographic"].contains(finish ?? "") {
            return 1
        }
        if !card.identity.variantID.contains("__") {
            return 2
        }
        return 3
    }
}
