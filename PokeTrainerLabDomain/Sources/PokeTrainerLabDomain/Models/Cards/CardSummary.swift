import Foundation

/// Lightweight catalog projection for list and artwork surfaces:
/// everything `PokemonCard` carries in plain columns, none of the
/// JSON-blob payloads (`pokemonDetails`, `trainerDetails`,
/// `energyDetails`, `rules`, rule marks). Loading the whole catalog
/// for a name/artwork/identity lookup used to decode up to five blobs
/// per card (performance audit 2026-12-19); summaries skip them.
///
/// Identity is still `(id, language)`: the same `id` can exist once
/// per language, so `id` alone is not a stable list identity across
/// languages — the same caveat `PokemonCard` already carries.
public struct CardSummary: Sendable, Hashable, Identifiable, Codable {
    public let id: String
    public let identity: CardIdentity
    public let name: String
    public let cardType: CardType
    public let language: CardLanguage
    public let setCode: String
    public let setAbbreviation: String
    public let regulationMark: String?
    public let collectorNumber: CollectorNumber
    public let rarity: CardRarity?
    public let foil: CardFoil?
    /// Illustrator credit when the catalog provides it; nil on rows
    /// persisted before schema v5, until the set re-syncs. Carried in
    /// the summary so owned-card search can match it without loading
    /// full card payloads.
    public let illustrator: String?
    public let sourceProvider: CardSourceProvider
    public let images: CardImages

    public init(
        id: String,
        identity: CardIdentity,
        name: String,
        cardType: CardType,
        language: CardLanguage,
        setCode: String,
        setAbbreviation: String = "",
        regulationMark: String? = nil,
        collectorNumber: CollectorNumber,
        rarity: CardRarity? = nil,
        foil: CardFoil? = nil,
        illustrator: String? = nil,
        sourceProvider: CardSourceProvider,
        images: CardImages
    ) {
        self.id = id
        self.identity = identity
        self.name = name
        self.cardType = cardType
        self.language = language
        self.setCode = setCode
        self.setAbbreviation = setAbbreviation
        self.regulationMark = regulationMark
        self.collectorNumber = collectorNumber
        self.rarity = rarity
        self.foil = foil
        self.illustrator = illustrator
        self.sourceProvider = sourceProvider
        self.images = images
    }

    /// Projection of a fully loaded card. `setIcon`, rule marks and
    /// source tags/subtype are deliberately dropped: they are not
    /// plain catalog columns, and a summary read from persistence
    /// could not carry them either.
    public init(card: PokemonCard) {
        self.init(
            id: card.id,
            identity: card.identity,
            name: card.name,
            cardType: card.cardType,
            language: card.language,
            setCode: card.setCode,
            setAbbreviation: card.setAbbreviation,
            regulationMark: card.regulationMark,
            collectorNumber: card.collectorNumber,
            rarity: card.rarity,
            foil: card.foil,
            illustrator: card.illustrator,
            sourceProvider: card.sourceMetadata.provider,
            images: card.images
        )
    }
}
