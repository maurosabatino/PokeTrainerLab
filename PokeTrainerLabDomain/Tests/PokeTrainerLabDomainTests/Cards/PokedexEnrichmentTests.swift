import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class PokedexEnrichmentTests {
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

    @Test
    func test_localizedName_appLanguageWinsWithoutFallbackFlag() {
        let value = enrichment(names: [
            PokedexLocalizedText(languageCode: "en", text: "Charizard"),
            PokedexLocalizedText(languageCode: "it", text: "Charizard"),
            PokedexLocalizedText(languageCode: "fr", text: "Dracaufeu")
        ])
        let french = value.localizedName(languageCode: "fr-FR")
        #expect((french?.text) == "Dracaufeu")
        #expect((french?.isFallback) == false)
    }

    @Test
    func test_flavorText_missingAppLanguageFallsBackToEnglishDeclared() {
        // PokéAPI has no Portuguese flavor text for most species: the
        // fallback must be flagged so the UI can declare it.
        let value = enrichment(flavorTexts: [
            PokedexLocalizedText(languageCode: "en", text: "Spits fire."),
            PokedexLocalizedText(languageCode: "it", text: "Sputa fuoco.")
        ])
        let portuguese = value.flavorText(languageCode: "pt")
        #expect((portuguese?.text) == "Spits fire.")
        #expect((portuguese?.languageCode) == "en")
        #expect((portuguese?.isFallback) == true)
        #expect((value.flavorText(languageCode: "it-IT")?.isFallback) == false)
    }

    @Test
    func test_flavorText_noEntriesReturnsNil() {
        #expect((enrichment().flavorText(languageCode: "it")) == nil)
    }

    @Test
    func test_generationRomanNumeral() {
        #expect((enrichment(generation: 1).generationRomanNumeral) == "I")
        #expect((enrichment(generation: 9).generationRomanNumeral) == "IX")
        #expect((enrichment(generation: nil).generationRomanNumeral) == nil)
        #expect((enrichment(generation: 42).generationRomanNumeral) == nil)
    }

    // MARK: - Varieties

    @Test
    func test_varietyDisplayLabel_stripsSpeciesSlugAndTitleCases() {
        let megaX = PokedexVariety(pokemonID: 10034, slug: "charizard-mega-x", isDefault: false, types: [])
        #expect((megaX.displayLabel(speciesSlug: "charizard")) == "Mega X")
        let alola = PokedexVariety(pokemonID: 10100, slug: "raichu-alola", isDefault: false, types: [])
        #expect((alola.displayLabel(speciesSlug: "raichu")) == "Alola")
        let base = PokedexVariety(pokemonID: 6, slug: "charizard", isDefault: true, types: ["fire"])
        #expect((base.displayLabel(speciesSlug: "charizard")) == nil)
    }

    @Test
    func test_types_comeFromDefaultVariety() {
        let value = enrichment(varieties: [
            PokedexVariety(pokemonID: 10034, slug: "charizard-mega-x", isDefault: false, types: ["fire", "dragon"]),
            PokedexVariety(pokemonID: 6, slug: "charizard", isDefault: true, types: ["fire", "flying"])
        ])
        #expect((value.types) == ["fire", "flying"])
    }

    // MARK: - Evolution chain

    @Test
    func test_evolutionStages_linearChain() {
        let chain = PokedexEvolutionNode(dexID: 4, slug: "charmander", evolvesTo: [
            PokedexEvolutionNode(dexID: 5, slug: "charmeleon", evolvesTo: [
                PokedexEvolutionNode(dexID: 6, slug: "charizard", evolvesTo: [])
            ])
        ])
        #expect((chain.stages.map { $0.map(\.dexID) }) == [[4], [5], [6]])
        #expect(chain.contains(dexID: 6))
        #expect(!(chain.contains(dexID: 25)))
    }

    @Test
    func test_evolutionStages_branchingChainSharesLevel() {
        let chain = PokedexEvolutionNode(dexID: 133, slug: "eevee", evolvesTo: [
            PokedexEvolutionNode(dexID: 134, slug: "vaporeon", evolvesTo: []),
            PokedexEvolutionNode(dexID: 135, slug: "jolteon", evolvesTo: []),
            PokedexEvolutionNode(dexID: 136, slug: "flareon", evolvesTo: [])
        ])
        #expect((chain.stages.map { $0.map(\.dexID) }) == [[133], [134, 135, 136]])
    }

    @Test
    func test_evolutionDisplayName_fromSlug() {
        let node = PokedexEvolutionNode(dexID: 122, slug: "mr-mime", evolvesTo: [])
        #expect((node.displayName) == "Mr Mime")
    }

    // MARK: - Artwork URLs

    @Test
    func test_artworkURLs_derivedFromPokemonID() {
        #expect((PokedexArtworkURLs.officialArtwork(pokemonID: 25)?.absoluteString) == "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/25.png")
        #expect((PokedexArtworkURLs.frontSprite(pokemonID: 25)?.absoluteString) == "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/25.png")
        // Variety ids (Mega Charizard X) derive the same way.
        #expect(PokedexArtworkURLs.officialArtwork(pokemonID: 10034)?
            .absoluteString.hasSuffix("/official-artwork/10034.png") == true)
        #expect((PokedexArtworkURLs.officialArtwork(pokemonID: 0)) == nil)
        #expect((PokedexArtworkURLs.frontSprite(pokemonID: -1)) == nil)
    }

    @Test
    func test_artwork_preferredIsOfficialThenSprite() {
        let sprite = PokedexArtworkURLs.frontSprite(pokemonID: 6)
        #expect((PokedexArtwork(officialArtworkURL: nil, frontSpriteURL: sprite).preferredURL) == sprite)
        #expect(PokedexArtwork(officialArtworkURL: nil, frontSpriteURL: nil).isEmpty)
    }

    @Test
    func test_artworkURLChain_lightweightSpriteFirstDetailedArtworkFirst() {
        let artwork = PokedexArtworkURLs.artwork(pokemonID: 6)
        #expect((artwork.urlChain(for: .lightweight).map(\.absoluteString)) == [
            "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/6.png",
            "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/6.png"
        ])
        #expect((artwork.urlChain(for: .detailed)) == Array(artwork.urlChain(for: .lightweight).reversed()))
        // Missing sprite degrades to artwork alone; identical URLs dedupe.
        let sprite = PokedexArtworkURLs.frontSprite(pokemonID: 6)
        #expect((PokedexArtwork(officialArtworkURL: sprite, frontSpriteURL: nil)
                .urlChain(for: .lightweight)) == ([sprite].compactMap { $0 }))
        #expect((PokedexArtwork(officialArtworkURL: sprite, frontSpriteURL: sprite)
                .urlChain(for: .detailed).count) == 1)
        #expect(PokedexArtwork(officialArtworkURL: nil, frontSpriteURL: nil)
            .urlChain(for: .lightweight).isEmpty)
    }

    @Test
    func test_speciesArtworkAndGeneration_derivedFromDexID() {
        let species = PokedexSpecies(
            dexID: 906, displayName: "Sprigatito", searchableNames: ["Sprigatito"], printings: []
        )
        #expect((species.generation) == 9)
        #expect((species.artwork) == (PokedexArtworkURLs.artwork(pokemonID: 906)))
    }

    // MARK: - Base stats

    @Test
    func test_baseStats_totalFractionAndCanonicalOrder() {
        let stats = [
            PokedexBaseStat(slug: "speed", value: 100),
            PokedexBaseStat(slug: "hp", value: 255),
            PokedexBaseStat(slug: "special-attack", value: 109),
            PokedexBaseStat(slug: "future-stat", value: 10)
        ]
        #expect((stats.baseStatTotal) == 474)
        #expect((stats.inCanonicalOrder.map(\.slug)) == ["hp", "special-attack", "speed", "future-stat"])
        #expect((PokedexBaseStat(slug: "hp", value: 255).fraction) == 1)
        #expect((PokedexBaseStat(slug: "hp", value: 999).fraction) == 1)
        #expect((PokedexBaseStat(slug: "hp", value: -5).value) == 0)
    }

    @Test
    func test_enrichmentProfile_comesFromDefaultVariety() {
        let value = enrichment(varieties: [
            PokedexVariety(
                pokemonID: 6, slug: "charizard", isDefault: true, types: ["fire", "flying"],
                heightDecimeters: 17, weightHectograms: 905,
                baseStats: [PokedexBaseStat(slug: "hp", value: 78)]
            )
        ])
        #expect((value.primaryType) == "fire")
        #expect((value.heightMeters) == 1.7)
        #expect((value.weightKilograms) == 90.5)
        #expect((value.baseStatTotal) == 78)
        // No declared artwork: derived sprites-repo URLs.
        #expect((value.artwork) == (PokedexArtworkURLs.artwork(pokemonID: 6)))
    }

    // MARK: - Generation from dex range

    @Test
    func test_generation_boundariesAndUnknownDex() {
        #expect((PokedexGeneration.generation(forDexID: 1)) == 1)
        #expect((PokedexGeneration.generation(forDexID: 151)) == 1)
        #expect((PokedexGeneration.generation(forDexID: 152)) == 2)
        #expect((PokedexGeneration.generation(forDexID: 905)) == 8)
        #expect((PokedexGeneration.generation(forDexID: 906)) == 9)
        #expect((PokedexGeneration.generation(forDexID: 1025)) == 9)
        #expect((PokedexGeneration.generation(forDexID: 1026)) == nil)
        #expect((PokedexGeneration.generation(forDexID: 0)) == nil)
        #expect((PokedexGeneration.romanNumeral(9)) == "IX")
    }

    @Test
    func test_availableGenerations_onlyPresentOnes() {
        #expect((PokedexGeneration.availableGenerations(dexIDs: [25, 906, 6, 152, 9999])) == [1, 2, 9])
        #expect((PokedexGeneration.availableGenerations(dexIDs: [])) == [])
    }

    @Test
    func test_filterSpecies_byGenerationAndQuery() {
        let species = [6, 25, 152, 906].map { dexID in
            PokedexSpecies(
                dexID: dexID, displayName: "Species\(dexID)",
                searchableNames: ["Species\(dexID)"], printings: []
            )
        }
        let useCase = FilterPokedexSpeciesUseCase()
        #expect((useCase.execute(.init(species: species, query: "", generation: 1)).map(\.dexID)) == [6, 25])
        #expect((useCase.execute(.init(species: species, query: "species9", generation: 9)).map(\.dexID)) == [906])
        #expect((useCase.execute(.init(species: species, query: "", generation: 3)).map(\.dexID)) == [])
        #expect((useCase.execute(.init(species: species, query: "")).map(\.dexID)) == [6, 25, 152, 906])
    }
}
