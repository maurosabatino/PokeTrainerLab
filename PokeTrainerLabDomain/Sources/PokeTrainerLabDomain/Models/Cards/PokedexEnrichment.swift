import Foundation

/// One localized string from PokéAPI (`names`, `genera`,
/// `flavor_text_entries`), kept with its PokéAPI language code
/// ("it", "en", "fr", …) so the UI can declare fallbacks honestly.
public struct PokedexLocalizedText: Sendable, Hashable, Codable {
    public let languageCode: String
    public let text: String

    public init(languageCode: String, text: String) {
        self.languageCode = languageCode
        self.text = text
    }
}

/// A localized text resolved for display: `isFallback` is true when the
/// app language was unavailable and English (or the first entry) is
/// shown instead, so the UI can say so instead of passing it off as
/// localized.
public struct PokedexResolvedText: Sendable, Hashable {
    public let text: String
    public let languageCode: String
    public let isFallback: Bool

    public init(text: String, languageCode: String, isFallback: Bool) {
        self.text = text
        self.languageCode = languageCode
        self.isFallback = isFallback
    }
}

/// One form/variety of a species (default, Mega X/Y, regional, Gigantamax
/// …). `types` holds PokéAPI type slugs ("fire", "flying") and is empty
/// when that variety was not fetched (fetch cap) — never invented.
/// The same holds for `artwork`, `heightDecimeters`,
/// `weightHectograms` and `baseStats`: present only for fetched
/// varieties, nil/empty otherwise.
public struct PokedexVariety: Sendable, Hashable, Codable, Identifiable {
    public let pokemonID: Int
    /// PokéAPI slug, e.g. "charizard-mega-x".
    public let slug: String
    public let isDefault: Bool
    public let types: [String]
    /// Artwork declared by the fetched `pokemon/{id}` payload.
    public let artwork: PokedexArtwork?
    /// PokéAPI units: decimetres (17 = 1.7 m), hectograms (905 = 90.5 kg).
    public let heightDecimeters: Int?
    public let weightHectograms: Int?
    public let baseStats: [PokedexBaseStat]

    public init(
        pokemonID: Int,
        slug: String,
        isDefault: Bool,
        types: [String],
        artwork: PokedexArtwork? = nil,
        heightDecimeters: Int? = nil,
        weightHectograms: Int? = nil,
        baseStats: [PokedexBaseStat] = []
    ) {
        self.pokemonID = pokemonID
        self.slug = slug
        self.isDefault = isDefault
        self.types = types
        self.artwork = artwork
        self.heightDecimeters = heightDecimeters
        self.weightHectograms = weightHectograms
        self.baseStats = baseStats
    }

    /// Declared artwork first; each missing URL (unfetched variety or
    /// null in the payload) falls back to the deterministic
    /// sprites-repo URL, then the UI falls back to the card image.
    public var displayArtwork: PokedexArtwork {
        let derived = PokedexArtworkURLs.artwork(pokemonID: pokemonID)
        return PokedexArtwork(
            officialArtworkURL: artwork?.officialArtworkURL ?? derived.officialArtworkURL,
            frontSpriteURL: artwork?.frontSpriteURL ?? derived.frontSpriteURL
        )
    }

    public var heightMeters: Double? { heightDecimeters.map { Double($0) / 10 } }
    public var weightKilograms: Double? { weightHectograms.map { Double($0) / 10 } }
    public var baseStatTotal: Int { baseStats.baseStatTotal }

    public var id: Int { pokemonID }

    /// Human label from the slug: the species slug prefix is stripped and
    /// the rest title-cased ("charizard-mega-x" -> "Mega X",
    /// "raichu-alola" -> "Alola"). The default variety returns nil so the
    /// UI can use its localized "Base form" label.
    public func displayLabel(speciesSlug: String) -> String? {
        guard !isDefault else { return nil }
        var rest = slug
        let prefix = speciesSlug + "-"
        if rest.hasPrefix(prefix) {
            rest = String(rest.dropFirst(prefix.count))
        }
        let words = rest.split(separator: "-").map { word -> String in
            word.count == 1 ? word.uppercased() : word.prefix(1).uppercased() + word.dropFirst()
        }
        return words.isEmpty ? slug : words.joined(separator: " ")
    }
}

/// One node of an evolution chain. Branching chains (Eevee) keep their
/// tree shape; `stages` flattens by depth for display.
public struct PokedexEvolutionNode: Sendable, Hashable, Codable, Identifiable {
    public let dexID: Int
    /// PokéAPI species slug, e.g. "charmeleon".
    public let slug: String
    public let evolvesTo: [PokedexEvolutionNode]

    public init(dexID: Int, slug: String, evolvesTo: [PokedexEvolutionNode]) {
        self.dexID = dexID
        self.slug = slug
        self.evolvesTo = evolvesTo
    }

    public var id: Int { dexID }

    /// Display name from the slug ("mr-mime" -> "Mr Mime"); the localized
    /// species name replaces it in the UI when that species is opened.
    public var displayName: String {
        slug.split(separator: "-")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    /// Depth levels of the chain: `[[Charmander], [Charmeleon],
    /// [Charizard]]`, Eevee's evolutions share one level.
    public var stages: [[PokedexEvolutionNode]] {
        var levels: [[PokedexEvolutionNode]] = []
        var frontier = [self]
        while !frontier.isEmpty {
            levels.append(frontier)
            frontier = frontier.flatMap(\.evolvesTo)
        }
        return levels
    }

    /// Derived artwork for this stage (dex number = default form id),
    /// so evolution cells need no per-stage fetch.
    public var artwork: PokedexArtwork {
        PokedexArtworkURLs.artwork(pokemonID: dexID)
    }

    public func contains(dexID: Int) -> Bool {
        self.dexID == dexID || evolvesTo.contains { $0.contains(dexID: dexID) }
    }
}

/// PokéAPI enrichment for one species, fetched on demand when the
/// species detail opens and cached aggressively on device. Descriptive
/// species data plus the default form's official artwork; card
/// printings and card images stay TCGDex/local-catalog data.
public struct PokedexSpeciesEnrichment: Sendable, Hashable, Codable {
    public let dexID: Int
    /// PokéAPI species slug, e.g. "charizard".
    public let slug: String
    public let localizedNames: [PokedexLocalizedText]
    public let genera: [PokedexLocalizedText]
    /// One Pokédex description per language (latest game entry wins).
    public let flavorTexts: [PokedexLocalizedText]
    /// Generation number (1 = Kanto …), nil if PokéAPI omitted it.
    public let generation: Int?
    /// Default variety first, then the others in PokéAPI order.
    public let varieties: [PokedexVariety]
    public let evolutionChain: PokedexEvolutionNode?
    public let fetchedAt: Date

    public init(
        dexID: Int,
        slug: String,
        localizedNames: [PokedexLocalizedText],
        genera: [PokedexLocalizedText],
        flavorTexts: [PokedexLocalizedText],
        generation: Int?,
        varieties: [PokedexVariety],
        evolutionChain: PokedexEvolutionNode?,
        fetchedAt: Date
    ) {
        self.dexID = dexID
        self.slug = slug
        self.localizedNames = localizedNames
        self.genera = genera
        self.flavorTexts = flavorTexts
        self.generation = generation
        self.varieties = varieties
        self.evolutionChain = evolutionChain
        self.fetchedAt = fetchedAt
    }

    public var defaultVariety: PokedexVariety? {
        varieties.first(where: \.isDefault) ?? varieties.first
    }

    /// Types of the default variety (slugs, slot order).
    public var types: [String] { defaultVariety?.types ?? [] }

    /// First type slug, driving the detail hero gradient.
    public var primaryType: String? { types.first }

    /// Default-form artwork: payload-declared URLs first, derived
    /// sprites-repo URLs when the variety was not fetched.
    public var artwork: PokedexArtwork {
        defaultVariety?.displayArtwork ?? PokedexArtworkURLs.artwork(pokemonID: dexID)
    }

    public var heightMeters: Double? { defaultVariety?.heightMeters }
    public var weightKilograms: Double? { defaultVariety?.weightKilograms }

    /// Default-form base stats in canonical display order.
    public var baseStats: [PokedexBaseStat] {
        (defaultVariety?.baseStats ?? []).inCanonicalOrder
    }

    public var baseStatTotal: Int { baseStats.baseStatTotal }

    public func localizedName(languageCode: String) -> PokedexResolvedText? {
        Self.resolve(localizedNames, languageCode: languageCode)
    }

    public func genus(languageCode: String) -> PokedexResolvedText? {
        Self.resolve(genera, languageCode: languageCode)
    }

    public func flavorText(languageCode: String) -> PokedexResolvedText? {
        Self.resolve(flavorTexts, languageCode: languageCode)
    }

    /// App language first, English as the declared fallback, then the
    /// first entry available. Language codes compare on their primary
    /// subtag so "it-IT" matches PokéAPI's "it".
    static func resolve(
        _ entries: [PokedexLocalizedText],
        languageCode: String
    ) -> PokedexResolvedText? {
        let wanted = primarySubtag(languageCode)
        if let match = entries.first(where: { primarySubtag($0.languageCode) == wanted }) {
            return PokedexResolvedText(text: match.text, languageCode: match.languageCode, isFallback: false)
        }
        if let english = entries.first(where: { primarySubtag($0.languageCode) == "en" }) {
            return PokedexResolvedText(text: english.text, languageCode: english.languageCode, isFallback: true)
        }
        guard let first = entries.first else { return nil }
        return PokedexResolvedText(text: first.text, languageCode: first.languageCode, isFallback: true)
    }

    static func primarySubtag(_ languageCode: String) -> String {
        languageCode.lowercased().split(separator: "-").first.map(String.init) ?? languageCode.lowercased()
    }

    /// "I"…"IX" for the generation label; nil outside the known range.
    public var generationRomanNumeral: String? {
        generation.flatMap(PokedexGeneration.romanNumeral)
    }
}
