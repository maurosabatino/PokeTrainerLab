import Foundation

/// Core card aggregate. All sub-types are value types — `PokemonCard` is the
/// unit of currency for filters, deck building, validation and collection logic.
public struct PokemonCard: Sendable, Hashable, Identifiable, Codable {
    /// Globally unique variant id (same as `identity.variantID`).
    public let id: String
    public let identity: CardIdentity
    public let name: String
    public let cardType: CardType
    public let language: CardLanguage
    public let setCode: String
    public let setAbbreviation: String
    public let setIcon: String?
    public let regulationMark: String?
    public let collectorNumber: CollectorNumber
    public let rarity: CardRarity?
    /// Illustrator credit when the catalog provides it; nil on rows
    /// persisted before the field existed, until the set re-syncs.
    public let illustrator: String?
    public let foil: CardFoil?
    public let ruleIdentity: CardRuleIdentity
    public let sourceMetadata: CardSourceMetadata
    public let images: CardImages
    public let pokemonDetails: PokemonDetails?
    public let trainerDetails: TrainerDetails?
    public let energyDetails: EnergyDetails?
    public let rules: [CardRuleBlock]

    public init(
        id: String,
        identity: CardIdentity,
        name: String,
        cardType: CardType,
        language: CardLanguage,
        setCode: String,
        setAbbreviation: String = "",
        setIcon: String? = nil,
        regulationMark: String? = nil,
        collectorNumber: CollectorNumber,
        rarity: CardRarity? = nil,
        illustrator: String? = nil,
        foil: CardFoil? = nil,
        ruleIdentity: CardRuleIdentity = CardRuleIdentity(),
        sourceMetadata: CardSourceMetadata,
        images: CardImages,
        pokemonDetails: PokemonDetails? = nil,
        trainerDetails: TrainerDetails? = nil,
        energyDetails: EnergyDetails? = nil,
        rules: [CardRuleBlock] = []
    ) {
        self.id = id
        self.identity = identity
        self.name = name
        self.cardType = cardType
        self.language = language
        self.setCode = setCode
        self.setAbbreviation = setAbbreviation
        self.setIcon = setIcon
        self.regulationMark = regulationMark
        self.collectorNumber = collectorNumber
        self.rarity = rarity
        self.illustrator = illustrator
        self.foil = foil
        self.ruleIdentity = ruleIdentity
        self.sourceMetadata = sourceMetadata
        self.images = images
        self.pokemonDetails = pokemonDetails
        self.trainerDetails = trainerDetails
        self.energyDetails = energyDetails
        self.rules = rules
    }
}
