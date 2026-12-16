import Foundation

struct LocalProfile: Codable, Equatable {
    var displayName: String
    var decks: [Deck]

    static let sample = LocalProfile(displayName: "Allenatore", decks: [Deck.starter])
}

struct Deck: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var notes: String
    var cards: [DeckCard]
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        notes: String = "",
        cards: [DeckCard] = [],
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.notes = notes
        self.cards = cards
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var totalCards: Int {
        cards.reduce(0) { $0 + $1.quantity }
    }

    var pokemonCount: Int {
        cards.filter(\.card.isPokemon).reduce(0) { $0 + $1.quantity }
    }

    var trainerCount: Int {
        cards.filter(\.card.isTrainer).reduce(0) { $0 + $1.quantity }
    }

    var energyCount: Int {
        cards.filter(\.card.isEnergy).reduce(0) { $0 + $1.quantity }
    }

    var validation: DeckValidation {
        DeckValidation(deck: self)
    }

    static let starter = Deck(
        name: "Primo mazzo",
        notes: "Bozza locale pronta per essere completata."
    )
}

struct DeckCard: Identifiable, Codable, Equatable {
    var id: String { card.id }
    var card: PokemonCard
    var quantity: Int
}

struct PokemonCardSummary: Identifiable, Codable, Hashable {
    let id: String
    let localId: String?
    let name: String
    let image: String?

    var setID: String {
        if let image,
           let url = URL(string: image) {
            let parts = url.pathComponents.filter { $0 != "/" }
            if parts.count >= 2 {
                return parts[parts.count - 2]
            }
        }

        if let separator = id.lastIndex(of: "-") {
            return String(id[..<separator])
        }

        return "unknown"
    }
}

struct PokemonSetBrief: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let logo: String?
    let symbol: String?
    let cardCount: SetCardCount?
}

struct SetCardCount: Codable, Hashable {
    let total: Int?
    let official: Int?
}

struct PokemonSetDetail: Codable, Hashable {
    let id: String?
    let name: String?
    let logo: String?
    let symbol: String?
    let cardCount: SetCardCount?
    let cards: [PokemonCardSummary]
}

struct PokemonCard: Identifiable, Codable, Hashable {
    let id: String
    let localId: String?
    let name: String
    let image: String?
    let category: String?
    let rarity: String?
    let illustrator: String?
    let description: String?
    let set: PokemonSetSummary?
    let hp: Int?
    let types: [String]?
    let evolveFrom: String?
    let stage: String?
    let abilities: [CardAbility]?
    let attacks: [CardAttack]?
    let weaknesses: [CardWeakness]?
    let resistances: [CardWeakness]?
    let retreat: Int?
    let energyType: String?
    let regulationMark: String?
    let legal: CardLegality?
    let updated: String?
    let variants: CardVariants?
    let pricing: CardPricing?

    var displaySet: String {
        self.set?.name ?? "Set sconosciuto"
    }

    var highImageURL: URL? {
        guard let image else { return nil }
        return URL(string: image + "/high.webp")
    }

    var isPokemon: Bool {
        category?.localizedCaseInsensitiveContains("pok") == true
    }

    var isTrainer: Bool {
        category?.localizedCaseInsensitiveContains("trainer") == true || category?.localizedCaseInsensitiveContains("allenatore") == true
    }

    var isEnergy: Bool {
        category?.localizedCaseInsensitiveContains("energ") == true
    }

    var isBasicPokemon: Bool {
        isPokemon && (stage?.localizedCaseInsensitiveCompare("Base") == .orderedSame)
    }

    var isBasicEnergy: Bool {
        isEnergy && (energyType?.localizedCaseInsensitiveCompare("Base") == .orderedSame)
    }

    var isRadiantPokemon: Bool {
        isPokemon && (rarity?.localizedCaseInsensitiveContains("lucente") == true || name.localizedCaseInsensitiveContains("lucente") || name.localizedCaseInsensitiveContains("radiant"))
    }
}

struct CardAbility: Codable, Hashable {
    let type: String?
    let name: String?
    let effect: String?
}

struct CardAttack: Codable, Hashable {
    let cost: [String]?
    let name: String?
    let effect: String?
    let damage: FlexibleText?
}

struct CardWeakness: Codable, Hashable {
    let type: String?
    let value: String?
}

struct CardVariants: Codable, Hashable {
    let firstEdition: Bool?
    let holo: Bool?
    let normal: Bool?
    let reverse: Bool?
    let wPromo: Bool?
}

struct FlexibleText: Codable, Hashable, CustomStringConvertible {
    let value: String

    var description: String { value }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            value = string
        } else if let int = try? container.decode(Int.self) {
            value = String(int)
        } else if let double = try? container.decode(Double.self) {
            value = String(double)
        } else {
            value = ""
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

struct PokemonSetSummary: Codable, Hashable {
    let id: String?
    let name: String?
    let logo: String?
    let symbol: String?
}

struct CardLegality: Codable, Hashable {
    let standard: Bool?
    let expanded: Bool?
}

struct CardPricing: Codable, Hashable {
    let cardmarket: MarketPrice?
}

struct MarketPrice: Codable, Hashable {
    let unit: String?
    let avg: Double?
    let low: Double?
    let trend: Double?
}

struct DeckValidation: Equatable {
    let totalCards: Int
    let hasExactlySixty: Bool
    let hasBasicPokemon: Bool
    let copyLimitViolations: [String]
    let radiantViolations: [String]

    init(deck: Deck) {
        totalCards = deck.totalCards
        hasExactlySixty = totalCards == 60
        hasBasicPokemon = deck.cards.contains { $0.card.isBasicPokemon && $0.quantity > 0 }

        let groupedByName = Dictionary(grouping: deck.cards, by: { $0.card.name.normalizedCardName })
        copyLimitViolations = groupedByName.compactMap { name, entries in
            guard entries.contains(where: { !$0.card.isBasicEnergy }) else { return nil }
            let total = entries.reduce(0) { $0 + $1.quantity }
            return total > 4 ? "\(name): \(total)" : nil
        }
        .sorted()

        let radiantCards = deck.cards.filter { $0.card.isRadiantPokemon && $0.quantity > 0 }
        let radiantTotal = radiantCards.reduce(0) { $0 + $1.quantity }
        if radiantTotal > 1 {
            radiantViolations = radiantCards.map { "\($0.card.name): \($0.quantity)" }.sorted()
        } else {
            radiantViolations = []
        }
    }

    var isLegal: Bool {
        hasExactlySixty && hasBasicPokemon && copyLimitViolations.isEmpty && radiantViolations.isEmpty
    }

    var statusText: String {
        if isLegal { return "Legale" }
        if totalCards < 60 { return "\(60 - totalCards) carte mancanti" }
        if totalCards > 60 { return "\(totalCards - 60) carte in eccesso" }
        return "Da controllare"
    }
}

extension String {
    var normalizedCardName: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
