import XCTest
@testable import PokeTrainerLabDomain

final class PokedexEnrichmentTests: XCTestCase {

    private func enrichment(
        names: [PokedexLocalizedText] = [],
        flavorTexts: [PokedexLocalizedText] = [],
        generation: Int? = nil,
        varieties: [PokedexVariety] = [],
        chain: PokedexEvolutionNode? = nil
    ) -> PokedexSpeciesEnrichment {
        PokedexSpeciesEnrichment(
            dexID: 6,
            slug: "charizard",
            localizedNames: names,
            genera: [],
            flavorTexts: flavorTexts,
            generation: generation,
            varieties: varieties,
            evolutionChain: chain,
            fetchedAt: Date(timeIntervalSince1970: 0)
        )
    }

    // MARK: - Localization resolution

    func test_localizedName_appLanguageWinsWithoutFallbackFlag() {
        let value = enrichment(names: [
            PokedexLocalizedText(languageCode: "en", text: "Charizard"),
            PokedexLocalizedText(languageCode: "it", text: "Charizard"),
            PokedexLocalizedText(languageCode: "fr", text: "Dracaufeu")
        ])
        let french = value.localizedName(languageCode: "fr-FR")
        XCTAssertEqual(french?.text, "Dracaufeu")
        XCTAssertEqual(french?.isFallback, false)
    }

    func test_flavorText_missingAppLanguageFallsBackToEnglishDeclared() {
        // PokéAPI has no Portuguese flavor text for most species: the
        // fallback must be flagged so the UI can declare it.
        let value = enrichment(flavorTexts: [
            PokedexLocalizedText(languageCode: "en", text: "Spits fire."),
            PokedexLocalizedText(languageCode: "it", text: "Sputa fuoco.")
        ])
        let portuguese = value.flavorText(languageCode: "pt")
        XCTAssertEqual(portuguese?.text, "Spits fire.")
        XCTAssertEqual(portuguese?.languageCode, "en")
        XCTAssertEqual(portuguese?.isFallback, true)
        XCTAssertEqual(value.flavorText(languageCode: "it-IT")?.isFallback, false)
    }

    func test_flavorText_noEntriesReturnsNil() {
        XCTAssertNil(enrichment().flavorText(languageCode: "it"))
    }

    func test_generationRomanNumeral() {
        XCTAssertEqual(enrichment(generation: 1).generationRomanNumeral, "I")
        XCTAssertEqual(enrichment(generation: 9).generationRomanNumeral, "IX")
        XCTAssertNil(enrichment(generation: nil).generationRomanNumeral)
        XCTAssertNil(enrichment(generation: 42).generationRomanNumeral)
    }

    // MARK: - Varieties

    func test_varietyDisplayLabel_stripsSpeciesSlugAndTitleCases() {
        let megaX = PokedexVariety(pokemonID: 10034, slug: "charizard-mega-x", isDefault: false, types: [])
        XCTAssertEqual(megaX.displayLabel(speciesSlug: "charizard"), "Mega X")
        let alola = PokedexVariety(pokemonID: 10100, slug: "raichu-alola", isDefault: false, types: [])
        XCTAssertEqual(alola.displayLabel(speciesSlug: "raichu"), "Alola")
        let base = PokedexVariety(pokemonID: 6, slug: "charizard", isDefault: true, types: ["fire"])
        XCTAssertNil(base.displayLabel(speciesSlug: "charizard"))
    }

    func test_types_comeFromDefaultVariety() {
        let value = enrichment(varieties: [
            PokedexVariety(pokemonID: 10034, slug: "charizard-mega-x", isDefault: false, types: ["fire", "dragon"]),
            PokedexVariety(pokemonID: 6, slug: "charizard", isDefault: true, types: ["fire", "flying"])
        ])
        XCTAssertEqual(value.types, ["fire", "flying"])
    }

    // MARK: - Evolution chain

    func test_evolutionStages_linearChain() {
        let chain = PokedexEvolutionNode(dexID: 4, slug: "charmander", evolvesTo: [
            PokedexEvolutionNode(dexID: 5, slug: "charmeleon", evolvesTo: [
                PokedexEvolutionNode(dexID: 6, slug: "charizard", evolvesTo: [])
            ])
        ])
        XCTAssertEqual(chain.stages.map { $0.map(\.dexID) }, [[4], [5], [6]])
        XCTAssertTrue(chain.contains(dexID: 6))
        XCTAssertFalse(chain.contains(dexID: 25))
    }

    func test_evolutionStages_branchingChainSharesLevel() {
        let chain = PokedexEvolutionNode(dexID: 133, slug: "eevee", evolvesTo: [
            PokedexEvolutionNode(dexID: 134, slug: "vaporeon", evolvesTo: []),
            PokedexEvolutionNode(dexID: 135, slug: "jolteon", evolvesTo: []),
            PokedexEvolutionNode(dexID: 136, slug: "flareon", evolvesTo: [])
        ])
        XCTAssertEqual(chain.stages.map { $0.map(\.dexID) }, [[133], [134, 135, 136]])
    }

    func test_evolutionDisplayName_fromSlug() {
        let node = PokedexEvolutionNode(dexID: 122, slug: "mr-mime", evolvesTo: [])
        XCTAssertEqual(node.displayName, "Mr Mime")
    }

    // MARK: - Artwork URLs

    func test_artworkURLs_derivedFromPokemonID() {
        XCTAssertEqual(
            PokedexArtworkURLs.officialArtwork(pokemonID: 25)?.absoluteString,
            "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/25.png"
        )
        XCTAssertEqual(
            PokedexArtworkURLs.frontSprite(pokemonID: 25)?.absoluteString,
            "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/25.png"
        )
        // Variety ids (Mega Charizard X) derive the same way.
        XCTAssertTrue(
            PokedexArtworkURLs.officialArtwork(pokemonID: 10034)?
                .absoluteString.hasSuffix("/official-artwork/10034.png") == true
        )
        XCTAssertNil(PokedexArtworkURLs.officialArtwork(pokemonID: 0))
        XCTAssertNil(PokedexArtworkURLs.frontSprite(pokemonID: -1))
    }

    func test_artwork_preferredIsOfficialThenSprite() {
        let sprite = PokedexArtworkURLs.frontSprite(pokemonID: 6)
        XCTAssertEqual(
            PokedexArtwork(officialArtworkURL: nil, frontSpriteURL: sprite).preferredURL,
            sprite
        )
        XCTAssertTrue(PokedexArtwork(officialArtworkURL: nil, frontSpriteURL: nil).isEmpty)
    }

    func test_artworkURLChain_lightweightSpriteFirstDetailedArtworkFirst() {
        let artwork = PokedexArtworkURLs.artwork(pokemonID: 6)
        XCTAssertEqual(
            artwork.urlChain(for: .lightweight).map(\.absoluteString),
            [
                "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/6.png",
                "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/6.png"
            ]
        )
        XCTAssertEqual(
            artwork.urlChain(for: .detailed),
            Array(artwork.urlChain(for: .lightweight).reversed())
        )
        // Missing sprite degrades to artwork alone; identical URLs dedupe.
        let sprite = PokedexArtworkURLs.frontSprite(pokemonID: 6)
        XCTAssertEqual(
            PokedexArtwork(officialArtworkURL: sprite, frontSpriteURL: nil)
                .urlChain(for: .lightweight),
            [sprite].compactMap { $0 }
        )
        XCTAssertEqual(
            PokedexArtwork(officialArtworkURL: sprite, frontSpriteURL: sprite)
                .urlChain(for: .detailed).count,
            1
        )
        XCTAssertTrue(
            PokedexArtwork(officialArtworkURL: nil, frontSpriteURL: nil)
                .urlChain(for: .lightweight).isEmpty
        )
    }

    func test_speciesArtworkAndGeneration_derivedFromDexID() {
        let species = PokedexSpecies(
            dexID: 906, displayName: "Sprigatito", searchableNames: ["Sprigatito"], printings: []
        )
        XCTAssertEqual(species.generation, 9)
        XCTAssertEqual(species.artwork, PokedexArtworkURLs.artwork(pokemonID: 906))
    }

    // MARK: - Base stats

    func test_baseStats_totalFractionAndCanonicalOrder() {
        let stats = [
            PokedexBaseStat(slug: "speed", value: 100),
            PokedexBaseStat(slug: "hp", value: 255),
            PokedexBaseStat(slug: "special-attack", value: 109),
            PokedexBaseStat(slug: "future-stat", value: 10)
        ]
        XCTAssertEqual(stats.baseStatTotal, 474)
        XCTAssertEqual(
            stats.inCanonicalOrder.map(\.slug),
            ["hp", "special-attack", "speed", "future-stat"]
        )
        XCTAssertEqual(PokedexBaseStat(slug: "hp", value: 255).fraction, 1)
        XCTAssertEqual(PokedexBaseStat(slug: "hp", value: 999).fraction, 1)
        XCTAssertEqual(PokedexBaseStat(slug: "hp", value: -5).value, 0)
    }

    func test_enrichmentProfile_comesFromDefaultVariety() {
        let value = enrichment(varieties: [
            PokedexVariety(
                pokemonID: 6, slug: "charizard", isDefault: true, types: ["fire", "flying"],
                heightDecimeters: 17, weightHectograms: 905,
                baseStats: [PokedexBaseStat(slug: "hp", value: 78)]
            )
        ])
        XCTAssertEqual(value.primaryType, "fire")
        XCTAssertEqual(value.heightMeters, 1.7)
        XCTAssertEqual(value.weightKilograms, 90.5)
        XCTAssertEqual(value.baseStatTotal, 78)
        // No declared artwork: derived sprites-repo URLs.
        XCTAssertEqual(value.artwork, PokedexArtworkURLs.artwork(pokemonID: 6))
    }

    // MARK: - Generation from dex range

    func test_generation_boundariesAndUnknownDex() {
        XCTAssertEqual(PokedexGeneration.generation(forDexID: 1), 1)
        XCTAssertEqual(PokedexGeneration.generation(forDexID: 151), 1)
        XCTAssertEqual(PokedexGeneration.generation(forDexID: 152), 2)
        XCTAssertEqual(PokedexGeneration.generation(forDexID: 905), 8)
        XCTAssertEqual(PokedexGeneration.generation(forDexID: 906), 9)
        XCTAssertEqual(PokedexGeneration.generation(forDexID: 1025), 9)
        XCTAssertNil(PokedexGeneration.generation(forDexID: 1026))
        XCTAssertNil(PokedexGeneration.generation(forDexID: 0))
        XCTAssertEqual(PokedexGeneration.romanNumeral(9), "IX")
    }

    func test_availableGenerations_onlyPresentOnes() {
        XCTAssertEqual(
            PokedexGeneration.availableGenerations(dexIDs: [25, 906, 6, 152, 9999]),
            [1, 2, 9]
        )
        XCTAssertEqual(PokedexGeneration.availableGenerations(dexIDs: []), [])
    }

    func test_filterSpecies_byGenerationAndQuery() {
        let species = [6, 25, 152, 906].map { dexID in
            PokedexSpecies(
                dexID: dexID, displayName: "Species\(dexID)",
                searchableNames: ["Species\(dexID)"], printings: []
            )
        }
        let useCase = FilterPokedexSpeciesUseCase()
        XCTAssertEqual(
            useCase.execute(.init(species: species, query: "", generation: 1)).map(\.dexID),
            [6, 25]
        )
        XCTAssertEqual(
            useCase.execute(.init(species: species, query: "species9", generation: 9)).map(\.dexID),
            [906]
        )
        XCTAssertEqual(
            useCase.execute(.init(species: species, query: "", generation: 3)).map(\.dexID),
            []
        )
        XCTAssertEqual(
            useCase.execute(.init(species: species, query: "")).map(\.dexID),
            [6, 25, 152, 906]
        )
    }
}
