import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class BuildPokedexUseCaseTests {
    private let useCase = BuildPokedexUseCase()
    private let filterUseCase = FilterPokedexSpeciesUseCase()

    private func card(
        _ id: String,
        _ name: String,
        dexIDs: [Int],
        set: String = "sv01",
        number: String = "1",
        cardType: CardType = .pokemon
    ) -> PokemonCard {
        TestCardFactory.make(.init(
            id: id,
            name: name,
            cardType: cardType,
            setCode: set,
            collectorNumberFull: number,
            collectorNumberNumerator: number,
            collectorNumberNumeric: Int(number),
            dexIDs: dexIDs
        ))
    }

    @Test
    func test_groupsPrintingsBySpeciesSortedByDexNumber() {
        let catalog = useCase.execute(.init(cards: [
            card("c2", "Charizard ex", dexIDs: [6], set: "sv03", number: "125"),
            card("p1", "Pikachu", dexIDs: [25], number: "62"),
            card("c1", "Charizard", dexIDs: [6], number: "10")
        ]))

        #expect((catalog.species.map(\.dexID)) == [6, 25])
        #expect((catalog.species[0].printings.count) == 2)
        #expect((catalog.species[0].cardCount) == 2)
        #expect((catalog.pokemonCardsWithoutDexID) == 0)
        #expect((catalog.pokemonCardsTotal) == 3)
    }

    @Test
    func test_displayNameIsShortestSingleSpeciesCardName() {
        let catalog = useCase.execute(.init(cards: [
            card("c1", "Mega Charizard X ex", dexIDs: [6], number: "13"),
            card("c2", "Charizard ex", dexIDs: [6], number: "125"),
            card("c3", "Charizard", dexIDs: [6], number: "10")
        ]))

        #expect((catalog.species.first?.displayName) == "Charizard")
    }

    @Test
    func testOfficialItalianSpeciesNamesDoNotDependOnJapanesePrintNames() {
        let catalog = useCase.execute(.init(
            cards: [
                card("weedle", "ビードル", dexIDs: [13]),
                card("kakuna", "コクーン", dexIDs: [14]),
                card("beedrill", "スピアーex", dexIDs: [15])
            ],
            ownedCopiesByVariantID: ["beedrill": 2],
            speciesLanguageCode: "it-IT"
        ))

        #expect((catalog.species.map(\.displayName)) == ["Weedle", "Kakuna", "Beedrill"])
        for query in ["Beedrill", "スピアーex"] {
            let results = filterUseCase.execute(.init(species: catalog.species, query: query))
            #expect((results.map(\.dexID)) == [15])
            #expect((results.first?.ownedCopies) == 2)
        }
        #expect((PokedexSpeciesNames.name(dexID: 6, languageCode: "fr-FR")) == "Dracaufeu")
        #expect((PokedexSpeciesNames.name(dexID: 6, languageCode: "ja-JP")) == "リザードン")
    }

    @Test
    func test_variantsOfSamePrintingGroupTogetherWithOwnership() {
        let catalog = useCase.execute(.init(
            cards: [
                card("p1", "Pikachu", dexIDs: [25], number: "62"),
                card("p1-reverse", "Pikachu", dexIDs: [25], number: "62"),
                card("p2", "Pikachu", dexIDs: [25], set: "sv02", number: "5")
            ],
            ownedCopiesByVariantID: ["p1": 2, "p1-reverse": 1]
        ))

        let pikachu = catalog.species(dexID: 25)
        #expect((pikachu?.printings.count) == 2)
        #expect((pikachu?.printings.first?.variants.count) == 2)
        #expect((pikachu?.printings.first?.ownedCopies) == 3)
        #expect((pikachu?.ownedPrintingsCount) == 1)
        #expect((pikachu?.ownedCopies) == 3)
    }

    @Test
    func test_cardsWithoutDexIDAreCountedNotGuessed() {
        let catalog = useCase.execute(.init(cards: [
            card("p1", "Pikachu", dexIDs: [25]),
            card("x1", "Mysterymon", dexIDs: []),
            card("t1", "Boss's Orders", dexIDs: [], cardType: .trainer)
        ]))

        #expect((catalog.species.map(\.dexID)) == [25])
        #expect((catalog.pokemonCardsWithoutDexID) == 1)
        #expect((catalog.pokemonCardsTotal) == 2)
    }

    @Test
    func test_multiSpeciesCardBelongsToEverySpecies() {
        let catalog = useCase.execute(.init(cards: [
            card("tag1", "Pikachu & Zekrom-GX", dexIDs: [25, 644], number: "33")
        ]))

        #expect((catalog.species.map(\.dexID)) == [25, 644])
        #expect((catalog.species(dexID: 644)?.cardCount) == 1)
    }

    @Test
    func test_filterByNameAndDexNumber() {
        let catalog = useCase.execute(.init(cards: [
            card("p1", "Pikachu", dexIDs: [25]),
            card("c1", "Charizard ex", dexIDs: [6]),
            card("f1", "Flabébé", dexIDs: [669])
        ]))

        #expect((filter(catalog, "pika").map(\.dexID)) == [25])
        #expect((filter(catalog, "charizard ex").map(\.dexID)) == [6])
        #expect((filter(catalog, "flabebe").map(\.dexID)) == [669])
        #expect((filter(catalog, "25").map(\.dexID)) == [25])
        #expect((filter(catalog, "#0025").map(\.dexID)) == [25])
        #expect((filter(catalog, "").count) == 3)
        #expect(filter(catalog, "missingno").isEmpty)
    }

    private func filter(_ catalog: PokedexCatalog, _ query: String) -> [PokedexSpecies] {
        filterUseCase.execute(.init(species: catalog.species, query: query))
    }

    @Test
    func test_legacyPokemonDetailsJSONWithoutDexIDsStillDecodes() throws {
        let legacy = #"{"stage":"Basic","hp":60,"types":["lightning"],"retreatCost":1}"#
        let decoded = try JSONDecoder().decode(PokemonDetails.self, from: Data(legacy.utf8))

        #expect((decoded.dexIDs) == [])
        #expect((decoded.hp) == 60)
    }

    @Test
    func test_dexIDsSanitizedAndRoundTripped() throws {
        let details = PokemonDetails(hp: 60, dexIDs: [25, 25, 0, -1, 6])
        #expect((details.dexIDs) == [6, 25])

        let data = try JSONEncoder().encode(details)
        let decoded = try JSONDecoder().decode(PokemonDetails.self, from: data)
        #expect(decoded == details)
    }
}
