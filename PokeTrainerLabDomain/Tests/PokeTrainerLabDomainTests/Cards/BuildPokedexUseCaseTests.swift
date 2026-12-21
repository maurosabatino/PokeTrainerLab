import XCTest
@testable import PokeTrainerLabDomain

final class BuildPokedexUseCaseTests: XCTestCase {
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

    func test_groupsPrintingsBySpeciesSortedByDexNumber() {
        let catalog = useCase.execute(.init(cards: [
            card("c2", "Charizard ex", dexIDs: [6], set: "sv03", number: "125"),
            card("p1", "Pikachu", dexIDs: [25], number: "62"),
            card("c1", "Charizard", dexIDs: [6], number: "10")
        ]))

        XCTAssertEqual(catalog.species.map(\.dexID), [6, 25])
        XCTAssertEqual(catalog.species[0].printings.count, 2)
        XCTAssertEqual(catalog.species[0].cardCount, 2)
        XCTAssertEqual(catalog.pokemonCardsWithoutDexID, 0)
        XCTAssertEqual(catalog.pokemonCardsTotal, 3)
    }

    func test_displayNameIsShortestSingleSpeciesCardName() {
        let catalog = useCase.execute(.init(cards: [
            card("c1", "Mega Charizard X ex", dexIDs: [6], number: "13"),
            card("c2", "Charizard ex", dexIDs: [6], number: "125"),
            card("c3", "Charizard", dexIDs: [6], number: "10")
        ]))

        XCTAssertEqual(catalog.species.first?.displayName, "Charizard")
    }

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

        XCTAssertEqual(catalog.species.map(\.displayName), ["Weedle", "Kakuna", "Beedrill"])
        for query in ["Beedrill", "スピアーex"] {
            let results = filterUseCase.execute(.init(species: catalog.species, query: query))
            XCTAssertEqual(results.map(\.dexID), [15])
            XCTAssertEqual(results.first?.ownedCopies, 2)
        }
        XCTAssertEqual(PokedexSpeciesNames.name(dexID: 6, languageCode: "fr-FR"), "Dracaufeu")
        XCTAssertEqual(PokedexSpeciesNames.name(dexID: 6, languageCode: "ja-JP"), "リザードン")
    }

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
        XCTAssertEqual(pikachu?.printings.count, 2)
        XCTAssertEqual(pikachu?.printings.first?.variants.count, 2)
        XCTAssertEqual(pikachu?.printings.first?.ownedCopies, 3)
        XCTAssertEqual(pikachu?.ownedPrintingsCount, 1)
        XCTAssertEqual(pikachu?.ownedCopies, 3)
    }

    func test_cardsWithoutDexIDAreCountedNotGuessed() {
        let catalog = useCase.execute(.init(cards: [
            card("p1", "Pikachu", dexIDs: [25]),
            card("x1", "Mysterymon", dexIDs: []),
            card("t1", "Boss's Orders", dexIDs: [], cardType: .trainer)
        ]))

        XCTAssertEqual(catalog.species.map(\.dexID), [25])
        XCTAssertEqual(catalog.pokemonCardsWithoutDexID, 1)
        XCTAssertEqual(catalog.pokemonCardsTotal, 2)
    }

    func test_multiSpeciesCardBelongsToEverySpecies() {
        let catalog = useCase.execute(.init(cards: [
            card("tag1", "Pikachu & Zekrom-GX", dexIDs: [25, 644], number: "33")
        ]))

        XCTAssertEqual(catalog.species.map(\.dexID), [25, 644])
        XCTAssertEqual(catalog.species(dexID: 644)?.cardCount, 1)
    }

    func test_filterByNameAndDexNumber() {
        let catalog = useCase.execute(.init(cards: [
            card("p1", "Pikachu", dexIDs: [25]),
            card("c1", "Charizard ex", dexIDs: [6]),
            card("f1", "Flabébé", dexIDs: [669])
        ]))

        XCTAssertEqual(filter(catalog, "pika").map(\.dexID), [25])
        XCTAssertEqual(filter(catalog, "charizard ex").map(\.dexID), [6])
        XCTAssertEqual(filter(catalog, "flabebe").map(\.dexID), [669])
        XCTAssertEqual(filter(catalog, "25").map(\.dexID), [25])
        XCTAssertEqual(filter(catalog, "#0025").map(\.dexID), [25])
        XCTAssertEqual(filter(catalog, "").count, 3)
        XCTAssertTrue(filter(catalog, "missingno").isEmpty)
    }

    private func filter(_ catalog: PokedexCatalog, _ query: String) -> [PokedexSpecies] {
        filterUseCase.execute(.init(species: catalog.species, query: query))
    }

    func test_legacyPokemonDetailsJSONWithoutDexIDsStillDecodes() throws {
        let legacy = #"{"stage":"Basic","hp":60,"types":["lightning"],"retreatCost":1}"#
        let decoded = try JSONDecoder().decode(PokemonDetails.self, from: Data(legacy.utf8))

        XCTAssertEqual(decoded.dexIDs, [])
        XCTAssertEqual(decoded.hp, 60)
    }

    func test_dexIDsSanitizedAndRoundTripped() throws {
        let details = PokemonDetails(hp: 60, dexIDs: [25, 25, 0, -1, 6])
        XCTAssertEqual(details.dexIDs, [6, 25])

        let data = try JSONEncoder().encode(details)
        let decoded = try JSONDecoder().decode(PokemonDetails.self, from: data)
        XCTAssertEqual(decoded, details)
    }
}
