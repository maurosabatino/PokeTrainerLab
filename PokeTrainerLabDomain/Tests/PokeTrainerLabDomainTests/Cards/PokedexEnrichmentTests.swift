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
}
