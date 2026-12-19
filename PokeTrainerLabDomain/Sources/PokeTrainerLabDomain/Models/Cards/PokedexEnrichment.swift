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
public struct PokedexVariety: Sendable, Hashable, Codable, Identifiable {
    public let pokemonID: Int
    /// PokéAPI slug, e.g. "charizard-mega-x".
    public let slug: String
    public let isDefault: Bool
    public let types: [String]

    public init(pokemonID: Int, slug: String, isDefault: Bool, types: [String]) {
        self.pokemonID = pokemonID
        self.slug = slug
        self.isDefault = isDefault
        self.types = types
    }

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

    public func contains(dexID: Int) -> Bool {
        self.dexID == dexID || evolvesTo.contains { $0.contains(dexID: dexID) }
    }
}

/// PokéAPI enrichment for one species, fetched on demand when the
/// species detail opens and cached aggressively on device. Everything
/// here is descriptive species data; card printings and images stay
/// TCGDex/local-catalog data, and no official artwork is used.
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
        guard let generation else { return nil }
        let numerals = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
        guard numerals.indices.contains(generation - 1) else { return nil }
        return numerals[generation - 1]
    }
}
