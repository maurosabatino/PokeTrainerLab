import Foundation

public struct CardWeakness: Sendable, Hashable, Codable {
    public let types: [EnergyType]
    public let operatorSymbol: String?
    public let amount: Int?

    public init(types: [EnergyType], operatorSymbol: String? = nil, amount: Int? = nil) {
        self.types = types
        self.operatorSymbol = operatorSymbol
        self.amount = amount
    }
}

public struct PokemonDetails: Sendable, Hashable, Codable {
    public let stage: String?
    public let stageText: String?
    public let hp: Int?
    public let types: [EnergyType]
    public let weakness: CardWeakness?
    public let retreatCost: Int?
    /// National Pokédex numbers of the species depicted (TCGDex `dexId`).
    /// Usually one; TAG TEAM / multi-Pokémon cards carry several. Empty when
    /// the source does not declare it (older syncs, Malie-only cards): the
    /// Pokédex treats empty as "unknown", never guesses from the card name.
    public let dexIDs: [Int]

    public init(
        stage: String? = nil,
        stageText: String? = nil,
        hp: Int? = nil,
        types: [EnergyType] = [],
        weakness: CardWeakness? = nil,
        retreatCost: Int? = nil,
        dexIDs: [Int] = []
    ) {
        self.stage = stage
        self.stageText = stageText
        self.hp = hp
        self.types = types
        self.weakness = weakness
        self.retreatCost = retreatCost
        self.dexIDs = Self.sanitized(dexIDs)
    }

    /// Positive, deduplicated, ascending — one canonical shape everywhere.
    static func sanitized(_ dexIDs: [Int]) -> [Int] {
        Array(Set(dexIDs.filter { $0 > 0 })).sorted()
    }

    /// Copy with dex numbers filled in; used by the sync merge when the
    /// primary source lacks them but the fallback declares them.
    public func withDexIDs(_ dexIDs: [Int]) -> PokemonDetails {
        PokemonDetails(
            stage: stage,
            stageText: stageText,
            hp: hp,
            types: types,
            weakness: weakness,
            retreatCost: retreatCost,
            dexIDs: dexIDs
        )
    }

    private enum CodingKeys: String, CodingKey {
        case stage
        case stageText
        case hp
        case types
        case weakness
        case retreatCost
        case dexIDs
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        stage = try container.decodeIfPresent(String.self, forKey: .stage)
        stageText = try container.decodeIfPresent(String.self, forKey: .stageText)
        hp = try container.decodeIfPresent(Int.self, forKey: .hp)
        types = try container.decodeIfPresent([EnergyType].self, forKey: .types) ?? []
        weakness = try container.decodeIfPresent(CardWeakness.self, forKey: .weakness)
        retreatCost = try container.decodeIfPresent(Int.self, forKey: .retreatCost)
        // Absent in rows synced before the Pokédex existed: decode as unknown
        // instead of failing, so old catalogs keep loading and a resync
        // populates the numbers. No GRDB migration: details are a JSON blob.
        dexIDs = Self.sanitized(try container.decodeIfPresent([Int].self, forKey: .dexIDs) ?? [])
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(stage, forKey: .stage)
        try container.encodeIfPresent(stageText, forKey: .stageText)
        try container.encodeIfPresent(hp, forKey: .hp)
        try container.encode(types, forKey: .types)
        try container.encodeIfPresent(weakness, forKey: .weakness)
        try container.encodeIfPresent(retreatCost, forKey: .retreatCost)
        if !dexIDs.isEmpty {
            try container.encode(dexIDs, forKey: .dexIDs)
        }
    }
}
