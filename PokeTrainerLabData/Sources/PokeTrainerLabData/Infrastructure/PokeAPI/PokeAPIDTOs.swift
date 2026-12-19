import Foundation
import PokeTrainerLabDomain

/// PokéAPI v2 payloads, decoded defensively: every field the enrichment
/// does not strictly need is optional, so additive API changes or a
/// species with missing flavor text degrade to less UI, not a failure.
/// Modelled: descriptive fields plus, per form, types, height, weight,
/// base stats and artwork URLs (`sprites.other.official-artwork`).
struct PokeAPISpeciesDTO: Decodable {
    let id: Int
    let name: String
    let names: [PokeAPINameDTO]?
    let genera: [PokeAPIGenusDTO]?
    let flavorTextEntries: [PokeAPIFlavorTextDTO]?
    let generation: PokeAPIResourceDTO?
    let evolutionChain: PokeAPIResourceDTO?
    let varieties: [PokeAPIVarietyDTO]?

    enum CodingKeys: String, CodingKey {
        case id, name, names, genera, generation, varieties
        case flavorTextEntries = "flavor_text_entries"
        case evolutionChain = "evolution_chain"
    }
}

struct PokeAPINameDTO: Decodable {
    let name: String
    let language: PokeAPIResourceDTO
}

struct PokeAPIGenusDTO: Decodable {
    let genus: String
    let language: PokeAPIResourceDTO
}

struct PokeAPIFlavorTextDTO: Decodable {
    let flavorText: String
    let language: PokeAPIResourceDTO

    enum CodingKeys: String, CodingKey {
        case flavorText = "flavor_text"
        case language
    }
}

struct PokeAPIVarietyDTO: Decodable {
    let isDefault: Bool
    let pokemon: PokeAPIResourceDTO

    enum CodingKeys: String, CodingKey {
        case isDefault = "is_default"
        case pokemon
    }
}

/// A `{name, url}` reference; the numeric id is the URL's last path
/// component (species/variety/evolution-chain ids all work this way).
struct PokeAPIResourceDTO: Decodable {
    let name: String?
    let url: String

    var resourceID: Int? {
        url.split(separator: "/").last.flatMap { Int($0) }
    }
}

struct PokeAPIPokemonDTO: Decodable {
    let id: Int
    let name: String
    let types: [PokeAPITypeSlotDTO]?
    /// Decimetres (17 = 1.7 m).
    let height: Int?
    /// Hectograms (905 = 90.5 kg).
    let weight: Int?
    let stats: [PokeAPIStatDTO]?
    let sprites: PokeAPISpritesDTO?
}

struct PokeAPIStatDTO: Decodable {
    let baseStat: Int
    let stat: PokeAPIResourceDTO

    enum CodingKeys: String, CodingKey {
        case baseStat = "base_stat"
        case stat
    }
}

/// Only the two artwork URLs the UI uses; the rest of the sprites
/// tree (shiny, versions, …) is ignored by the decoder.
struct PokeAPISpritesDTO: Decodable {
    let frontDefault: String?
    let other: PokeAPIOtherSpritesDTO?

    enum CodingKeys: String, CodingKey {
        case frontDefault = "front_default"
        case other
    }
}

struct PokeAPIOtherSpritesDTO: Decodable {
    let officialArtwork: PokeAPIOfficialArtworkDTO?

    enum CodingKeys: String, CodingKey {
        case officialArtwork = "official-artwork"
    }
}

struct PokeAPIOfficialArtworkDTO: Decodable {
    let frontDefault: String?

    enum CodingKeys: String, CodingKey {
        case frontDefault = "front_default"
    }
}

struct PokeAPITypeSlotDTO: Decodable {
    let slot: Int
    let type: PokeAPIResourceDTO
}

struct PokeAPIEvolutionChainDTO: Decodable {
    let id: Int
    let chain: PokeAPIChainLinkDTO
}

/// Recursive chain link. Depth is bounded by evolution stages (≤ 3 in
/// practice); `maxDepth` guards decoding/mapping against a malformed
/// or hostile payload recursing without limit.
struct PokeAPIChainLinkDTO: Decodable {
    let species: PokeAPIResourceDTO
    let evolvesTo: [PokeAPIChainLinkDTO]?

    enum CodingKeys: String, CodingKey {
        case species
        case evolvesTo = "evolves_to"
    }
}

/// DTO -> Domain mapping, pure and unit-tested with fixture payloads.
enum PokeAPIMapper {
    static let maxEvolutionDepth = 6
    static let maxEvolutionNodes = 64

    static func enrichment(
        species: PokeAPISpeciesDTO,
        pokemonByID: [Int: PokeAPIPokemonDTO],
        evolutionChain: PokeAPIEvolutionChainDTO?,
        fetchedAt: Date
    ) -> PokedexSpeciesEnrichment {
        PokedexSpeciesEnrichment(
            dexID: species.id,
            slug: species.name,
            localizedNames: (species.names ?? []).map {
                PokedexLocalizedText(languageCode: $0.language.name ?? "", text: $0.name)
            }.filter { !$0.languageCode.isEmpty && !$0.text.isEmpty },
            genera: (species.genera ?? []).map {
                PokedexLocalizedText(languageCode: $0.language.name ?? "", text: $0.genus)
            }.filter { !$0.languageCode.isEmpty && !$0.text.isEmpty },
            flavorTexts: flavorTexts(species.flavorTextEntries ?? []),
            generation: species.generation?.resourceID,
            varieties: varieties(species.varieties ?? [], pokemonByID: pokemonByID),
            evolutionChain: evolutionChain.flatMap { node(from: $0.chain, depth: 0, budget: NodeBudget()) },
            fetchedAt: fetchedAt
        )
    }

    /// One description per language: PokéAPI lists entries oldest game
    /// first, so the last entry per language is the most recent text.
    /// Game line breaks/form feeds become spaces.
    static func flavorTexts(_ entries: [PokeAPIFlavorTextDTO]) -> [PokedexLocalizedText] {
        var order: [String] = []
        var latestByLanguage: [String: String] = [:]
        for entry in entries {
            guard let language = entry.language.name, !language.isEmpty else { continue }
            let cleaned = entry.flavorText
                .components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            guard !cleaned.isEmpty else { continue }
            if latestByLanguage[language] == nil { order.append(language) }
            latestByLanguage[language] = cleaned
        }
        return order.compactMap { language in
            latestByLanguage[language].map {
                PokedexLocalizedText(languageCode: language, text: $0)
            }
        }
    }

    /// Default variety first; types/artwork/stats only for varieties
    /// actually fetched (fetch cap), never invented for the rest.
    static func varieties(
        _ varieties: [PokeAPIVarietyDTO],
        pokemonByID: [Int: PokeAPIPokemonDTO]
    ) -> [PokedexVariety] {
        let mapped = varieties.compactMap { variety -> PokedexVariety? in
            guard let pokemonID = variety.pokemon.resourceID,
                  let slug = variety.pokemon.name else { return nil }
            let pokemon = pokemonByID[pokemonID]
            let types = (pokemon?.types ?? [])
                .sorted { $0.slot < $1.slot }
                .compactMap(\.type.name)
            return PokedexVariety(
                pokemonID: pokemonID,
                slug: slug,
                isDefault: variety.isDefault,
                types: types,
                artwork: pokemon.map(artwork(from:)),
                heightDecimeters: positive(pokemon?.height),
                weightHectograms: positive(pokemon?.weight),
                baseStats: baseStats(pokemon?.stats ?? [])
            )
        }
        return mapped.sorted { lhs, rhs in
            if lhs.isDefault != rhs.isDefault { return lhs.isDefault }
            return lhs.pokemonID < rhs.pokemonID
        }
    }

    /// Declared artwork URLs, HTTPS only: a payload pointing elsewhere
    /// (or nowhere) degrades to the derived sprites-repo URLs / card.
    static func artwork(from pokemon: PokeAPIPokemonDTO) -> PokedexArtwork {
        PokedexArtwork(
            officialArtworkURL: httpsURL(pokemon.sprites?.other?.officialArtwork?.frontDefault),
            frontSpriteURL: httpsURL(pokemon.sprites?.frontDefault)
        )
    }

    static func httpsURL(_ rawValue: String?) -> URL? {
        guard let rawValue, let url = URL(string: rawValue),
              url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    static func positive(_ value: Int?) -> Int? {
        guard let value, value > 0 else { return nil }
        return value
    }

    /// Base stats deduped by slug (first wins) in canonical order.
    static func baseStats(_ stats: [PokeAPIStatDTO]) -> [PokedexBaseStat] {
        var seen: Set<String> = []
        let mapped = stats.compactMap { stat -> PokedexBaseStat? in
            guard let slug = stat.stat.name, !slug.isEmpty,
                  seen.insert(slug).inserted else { return nil }
            return PokedexBaseStat(slug: slug, value: stat.baseStat)
        }
        return mapped.inCanonicalOrder
    }

    /// Reference-type counter so the node budget is shared across the
    /// whole recursive mapping instead of per branch.
    final class NodeBudget {
        var remaining = PokeAPIMapper.maxEvolutionNodes
    }

    static func node(
        from link: PokeAPIChainLinkDTO,
        depth: Int,
        budget: NodeBudget
    ) -> PokedexEvolutionNode? {
        guard depth <= maxEvolutionDepth, budget.remaining > 0,
              let dexID = link.species.resourceID,
              let slug = link.species.name else { return nil }
        budget.remaining -= 1
        let children = (link.evolvesTo ?? []).compactMap {
            node(from: $0, depth: depth + 1, budget: budget)
        }
        return PokedexEvolutionNode(dexID: dexID, slug: slug, evolvesTo: children)
    }
}
