import Foundation

/// Groups catalog cards into Pokédex species by the dex numbers declared in
/// `PokemonDetails.dexIDs`. Pure and deterministic: same input, same output.
public struct BuildPokedexUseCase: Sendable {
    public struct Input: Sendable {
        public let cards: [PokemonCard]
        public let speciesLanguageCode: String?
        /// Owned copies by physical variantID; absent means zero.
        public let ownedCopiesByVariantID: [String: Int]

        public init(
            cards: [PokemonCard], ownedCopiesByVariantID: [String: Int] = [:], speciesLanguageCode: String? = nil
        ) {
            self.cards = cards
            self.speciesLanguageCode = speciesLanguageCode
            self.ownedCopiesByVariantID = ownedCopiesByVariantID
        }
    }

    public init() {}

    public func execute(_ input: Input) -> PokedexCatalog {
        build(input, shouldCancel: false) ?? PokedexCatalog(species: [], pokemonCardsWithoutDexID: 0, pokemonCardsTotal: 0)
    }

    public func executeCancellable(_ input: Input) throws -> PokedexCatalog {
        guard let catalog = build(input, shouldCancel: true) else { throw CancellationError() }
        return catalog
    }

    private func build(_ input: Input, shouldCancel: Bool) -> PokedexCatalog? {
        var cardsByDexID: [Int: [PokemonCard]] = [:]
        var withoutDexID = 0
        var pokemonTotal = 0
        for (index, card) in input.cards.enumerated() {
            if shouldCancel, index.isMultiple(of: 512), Task.isCancelled { return nil }
            guard card.cardType == .pokemon else { continue }
            pokemonTotal += 1
            let dexIDs = card.pokemonDetails?.dexIDs ?? []
            guard !dexIDs.isEmpty else {
                withoutDexID += 1
                continue
            }
            // Multi-species cards (TAG TEAM) belong to every species shown.
            for dexID in dexIDs {
                cardsByDexID[dexID, default: []].append(card)
            }
        }
        var species: [PokedexSpecies] = []
        for dexID in cardsByDexID.keys.sorted() {
            if shouldCancel, Task.isCancelled { return nil }
            species.append(makeSpecies(dexID: dexID, cards: cardsByDexID[dexID] ?? [], input: input))
        }
        return PokedexCatalog(
            species: species,
            pokemonCardsWithoutDexID: withoutDexID,
            pokemonCardsTotal: pokemonTotal
        )
    }

    private func makeSpecies(dexID: Int, cards: [PokemonCard], input: Input) -> PokedexSpecies {
        let officialName = input.speciesLanguageCode.flatMap { PokedexSpeciesNames.name(dexID: dexID, languageCode: $0) }
        return PokedexSpecies(
            dexID: dexID,
            displayName: officialName ?? displayName(dexID: dexID, cards: cards),
            searchableNames: Array(Set(cards.map(\.name))).sorted(),
            printings: printings(cards: cards, input: input)
        )
    }

    /// Shortest name among cards depicting only this species ("Charizard"
    /// beats "Mega Charizard X ex"); falls back to the shortest name overall
    /// when the species only appears on multi-species cards.
    private func displayName(dexID: Int, cards: [PokemonCard]) -> String {
        let singleSpecies = cards.filter { $0.pokemonDetails?.dexIDs == [dexID] }
        let pool = singleSpecies.isEmpty ? cards : singleSpecies
        return pool.map(\.name).min { lhs, rhs in
            lhs.count == rhs.count ? lhs < rhs : lhs.count < rhs.count
        } ?? ""
    }

    private func printings(cards: [PokemonCard], input: Input) -> [PokedexPrinting] {
        var variantsByPrinting: [String: [PokemonCard]] = [:]
        for card in cards {
            let key = "\(card.language.identifier)|\(card.setCode)|\(card.collectorNumber.full)"
            variantsByPrinting[key, default: []].append(card)
        }
        return variantsByPrinting
            .map { key, variants -> PokedexPrinting in
                let sorted = variants.sorted { $0.id < $1.id }
                return PokedexPrinting(
                    id: key,
                    representative: sorted[0],
                    variants: sorted,
                    ownedCopies: Int.saturatedSum(sorted.map { max(0, input.ownedCopiesByVariantID[$0.id] ?? 0) })
                )
            }
            .sorted(by: printingOrder)
    }

    private func printingOrder(_ lhs: PokedexPrinting, _ rhs: PokedexPrinting) -> Bool {
        let left = lhs.representative
        let right = rhs.representative
        if left.setCode != right.setCode { return left.setCode < right.setCode }
        let leftNumber = left.collectorNumber.numeric ?? Int.max
        let rightNumber = right.collectorNumber.numeric ?? Int.max
        if leftNumber != rightNumber { return leftNumber < rightNumber }
        if left.collectorNumber.full != right.collectorNumber.full {
            return left.collectorNumber.full < right.collectorNumber.full
        }
        return left.id < right.id
    }
}

/// Species search by name (display or any card name, accent/case-insensitive)
/// or by dex number ("25", "#25", "0025" all find species 25; a numeric
/// query also prefix-matches, so "2" surfaces the 2xx range after #2).
public struct FilterPokedexSpeciesUseCase: Sendable {
    public struct Input: Sendable {
        public let species: [PokedexSpecies]
        public let query: String
        /// Generation filter (1 = Kanto …), derived from dex ranges;
        /// nil shows every generation.
        public let generation: Int?

        public init(species: [PokedexSpecies], query: String, generation: Int? = nil) {
            self.species = species
            self.query = query
            self.generation = generation
        }
    }

    public init() {}

    public func execute(_ input: Input) -> [PokedexSpecies] {
        let pool = input.generation.map { generation in
            input.species.filter { $0.generation == generation }
        } ?? input.species
        let query = input.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return pool }
        let digits = query.hasPrefix("#") ? String(query.dropFirst()) : query
        if !digits.isEmpty, digits.allSatisfy(\.isNumber), let number = Int(digits) {
            return pool.filter { species in
                species.dexID == number || String(species.dexID).hasPrefix(digits)
            }
        }
        // Only the query is folded here; species names were folded once
        // when the catalog was built (PokedexSpecies.foldedSearchableNames).
        let foldedQuery = query.normalizedForSearch
        return pool.filter { species in
            species.foldedSearchableNames.contains { $0.contains(foldedQuery) }
        }
    }
}
