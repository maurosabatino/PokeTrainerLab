import Foundation

/// One printing of a species: same set + collector number, possibly several
/// physical variants (regular / reverse holo / etch …) sharing the slot.
public struct PokedexPrinting: Sendable, Hashable, Identifiable {
    public let id: String
    /// First variant, used for the thumbnail and the detail link target.
    public let representative: PokemonCard
    public let variants: [PokemonCard]
    public let ownedCopies: Int

    public init(id: String, representative: PokemonCard, variants: [PokemonCard], ownedCopies: Int) {
        self.id = id
        self.representative = representative
        self.variants = variants
        self.ownedCopies = ownedCopies
    }

    public var isOwned: Bool { ownedCopies > 0 }
}

/// A Pokédex species as the local catalog knows it: every printing whose
/// card declares this dex number. The display name comes from the catalog
/// itself (shortest single-species card name, e.g. "Charizard" among the
/// "Charizard ex" printings) — no bundled species list, no invented names.
public struct PokedexSpecies: Sendable, Hashable, Identifiable {
    public let dexID: Int
    public let displayName: String
    /// Every distinct card name declaring this dex number; search matches
    /// against these too, so "charizard ex" still finds the species.
    public let searchableNames: [String]
    /// `searchableNames` folded once at build time. Folding is the
    /// expensive part of species search; doing it per keystroke over every
    /// name of every species (the previous behaviour) made typing cost
    /// O(species x names) string folds on the main actor.
    public let foldedSearchableNames: [String]
    public let printings: [PokedexPrinting]

    public init(dexID: Int, displayName: String, searchableNames: [String], printings: [PokedexPrinting]) {
        self.dexID = dexID
        self.displayName = displayName
        self.searchableNames = searchableNames
        foldedSearchableNames = searchableNames.map(\.normalizedForSearch)
        self.printings = printings
    }

    public var id: Int { dexID }
    public var cardCount: Int { printings.reduce(0) { $0 + $1.variants.count } }
    public var ownedCopies: Int { Int.saturatedSum(printings.map(\.ownedCopies)) }
    public var ownedPrintingsCount: Int { printings.filter(\.isOwned).count }
    /// Representative card image for the species row (a real TCGDex card
    /// image from the catalog), used as the last artwork fallback.
    public var representativeCard: PokemonCard? { printings.first?.representative }

    /// Official artwork derived from the dex number (see
    /// `PokedexArtworkURLs`): list cells load it on demand through the
    /// image cache, with no per-cell PokéAPI fetch.
    public var artwork: PokedexArtwork { PokedexArtworkURLs.artwork(pokemonID: dexID) }

    /// Generation from the dex range alone; nil past the known dex.
    public var generation: Int? { PokedexGeneration.generation(forDexID: dexID) }
}

/// Result of building the Pokédex from the local catalog. Cards without a
/// dex number are counted, not silently dropped, so the UI can say honestly
/// how much of the catalog is not in the Pokédex yet (resync populates it).
public struct PokedexCatalog: Sendable, Hashable {
    public let species: [PokedexSpecies]
    public let pokemonCardsWithoutDexID: Int
    public let pokemonCardsTotal: Int

    public init(species: [PokedexSpecies], pokemonCardsWithoutDexID: Int, pokemonCardsTotal: Int) {
        self.species = species
        self.pokemonCardsWithoutDexID = pokemonCardsWithoutDexID
        self.pokemonCardsTotal = pokemonCardsTotal
    }

    public func species(dexID: Int) -> PokedexSpecies? {
        species.first { $0.dexID == dexID }
    }
}
