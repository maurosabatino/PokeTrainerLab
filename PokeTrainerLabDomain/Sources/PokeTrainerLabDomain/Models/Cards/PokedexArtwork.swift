import Foundation

/// Artwork URLs for one Pokémon form, as declared by PokéAPI in
/// `sprites.other.official-artwork.front_default` (preferred) and
/// `sprites.front_default` (classic sprite fallback). Either may be nil
/// when PokéAPI has no image for the form; the UI then falls back to
/// the TCGDex card image from the local catalog.
public struct PokedexArtwork: Sendable, Hashable, Codable {
    public let officialArtworkURL: URL?
    public let frontSpriteURL: URL?

    public init(officialArtworkURL: URL?, frontSpriteURL: URL?) {
        self.officialArtworkURL = officialArtworkURL
        self.frontSpriteURL = frontSpriteURL
    }

    public var preferredURL: URL? { officialArtworkURL ?? frontSpriteURL }
    public var isEmpty: Bool { preferredURL == nil }

    /// Ordered remote-image fallback chain for a presentation. List and
    /// evolution cells use the lightweight classic sprite first (small
    /// PNG, cheap to download and cache); the detail hero and forms use
    /// the official artwork first. The other image stays as fallback,
    /// deduplicated, before the UI's TCGDex card / placeholder step.
    public func urlChain(for presentation: PokedexArtworkPresentation) -> [URL] {
        let ordered: [URL?] = switch presentation {
        case .lightweight: [frontSpriteURL, officialArtworkURL]
        case .detailed: [officialArtworkURL, frontSpriteURL]
        }
        var seen: Set<URL> = []
        return ordered.compactMap { $0 }.filter { seen.insert($0).inserted }
    }
}

/// How species imagery is presented: `lightweight` for dense surfaces
/// (species list, evolution chips) where the small front sprite keeps
/// downloads and the image cache light; `detailed` for the species
/// hero and form rows, where the official artwork is the point.
public enum PokedexArtworkPresentation: Sendable, Hashable {
    case lightweight
    case detailed
}

/// Deterministic artwork URLs in the PokéAPI sprites repository.
///
/// Verified pattern (the same URLs PokéAPI returns in
/// `sprites.other.official-artwork.front_default` /
/// `sprites.front_default`, e.g. for Charizard #6):
/// `https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/{id}.png`
/// and `.../sprites/pokemon/{id}.png`, where `{id}` is the Pokémon id
/// (the dex number for the default form, the variety id for forms).
///
/// Deriving the URL from the id lets list and evolution cells show
/// artwork with no per-cell API fetch: only cells SwiftUI actually
/// renders load an image, through the shared disk cache. The detail
/// screen still prefers the URLs declared by the fetched
/// `pokemon/{id}` payload, so a future sprites-repo move is honoured
/// there first; a derived URL that 404s degrades to sprite, then to
/// the TCGDex card image.
public enum PokedexArtworkURLs {
    private static let spritesBase =
        "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon"

    public static func officialArtwork(pokemonID: Int) -> URL? {
        guard pokemonID > 0 else { return nil }
        return URL(string: "\(spritesBase)/other/official-artwork/\(pokemonID).png")
    }

    public static func frontSprite(pokemonID: Int) -> URL? {
        guard pokemonID > 0 else { return nil }
        return URL(string: "\(spritesBase)/\(pokemonID).png")
    }

    /// Derived artwork pair for a form id (dex number or variety id).
    public static func artwork(pokemonID: Int) -> PokedexArtwork {
        PokedexArtwork(
            officialArtworkURL: officialArtwork(pokemonID: pokemonID),
            frontSpriteURL: frontSprite(pokemonID: pokemonID)
        )
    }
}

/// One base statistic of a form (`stats[]` in `pokemon/{id}`).
/// `slug` is the PokéAPI stat name ("hp", "special-attack", …) kept
/// verbatim so unknown future stats survive; `kind` classifies the
/// six known ones for ordering and localized labels.
public struct PokedexBaseStat: Sendable, Hashable, Codable, Identifiable {
    public enum Kind: String, Sendable, Hashable, Codable, CaseIterable {
        case hp
        case attack
        case defense
        case specialAttack = "special-attack"
        case specialDefense = "special-defense"
        case speed

        /// Canonical Pokédex display order.
        public var sortOrder: Int {
            switch self {
            case .hp: 0
            case .attack: 1
            case .defense: 2
            case .specialAttack: 3
            case .specialDefense: 4
            case .speed: 5
            }
        }
    }

    /// Highest base stat in the games (Blissey HP); bars scale to it.
    public static let maximumValue = 255

    public let slug: String
    public let value: Int

    public init(slug: String, value: Int) {
        self.slug = slug
        self.value = max(0, value)
    }

    public var id: String { slug }
    public var kind: Kind? { Kind(rawValue: slug) }

    /// Bar fill fraction in `0...1`, clamped for out-of-range values.
    public var fraction: Double {
        min(1, Double(value) / Double(Self.maximumValue))
    }
}

public extension Array where Element == PokedexBaseStat {
    /// Sum of base stats (the familiar BST), saturated like ownership.
    var baseStatTotal: Int { Int.saturatedSum(map(\.value)) }

    /// Known stats in canonical order, unknown slugs last in API order.
    var inCanonicalOrder: [PokedexBaseStat] {
        enumerated()
            .sorted { lhs, rhs in
                let left = lhs.element.kind?.sortOrder ?? Int.max
                let right = rhs.element.kind?.sortOrder ?? Int.max
                return left == right ? lhs.offset < rhs.offset : left < right
            }
            .map(\.element)
    }
}

/// Game generation derived from the dex number alone, so the species
/// list can offer generation filters with no PokéAPI fetch at all.
/// Ranges are the National Pokédex boundaries per generation; dex
/// numbers past the last known generation return nil (unfiltered)
/// instead of being guessed into a generation.
public enum PokedexGeneration {
    /// Inclusive dex ranges, index + 1 = generation number.
    public static let dexRanges: [ClosedRange<Int>] = [
        1...151, // I — Kanto
        152...251, // II — Johto
        252...386, // III — Hoenn
        387...493, // IV — Sinnoh
        494...649, // V — Unova
        650...721, // VI — Kalos
        722...809, // VII — Alola
        810...905, // VIII — Galar
        906...1025 // IX — Paldea
    ]

    public static func generation(forDexID dexID: Int) -> Int? {
        dexRanges.firstIndex { $0.contains(dexID) }.map { $0 + 1 }
    }

    /// Generations actually present among the given dex numbers,
    /// ascending — the filter chips the list can honestly offer.
    public static func availableGenerations(dexIDs: [Int]) -> [Int] {
        Array(Set(dexIDs.compactMap(generation(forDexID:)))).sorted()
    }

    /// "I"…"IX" for filter/label use; nil outside the known range.
    public static func romanNumeral(_ generation: Int) -> String? {
        let numerals = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
        guard numerals.indices.contains(generation - 1) else { return nil }
        return numerals[generation - 1]
    }
}
