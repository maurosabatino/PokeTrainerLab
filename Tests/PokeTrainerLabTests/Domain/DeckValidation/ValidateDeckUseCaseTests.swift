import XCTest
@testable import PokeTrainerLab

final class ValidateDeckUseCaseTests: XCTestCase {
    func test_execute_reportsInvalidTotalCards() {
        let sut = ValidateDeckUseCase()

        let card = TestPokemonCardFactory.make(
            id: "por_62",
            name: "Meowth ex",
            cardType: .pokemon,
            setCode: "POR",
            collectorNumber: "62",
            functionalCardID: "tcgl_archetype_meowth_ex",
            deckLimitID: "decklimit_pokemon_meowth-ex"
        )

        let deck = Deck(
            name: "Invalid Deck",
            cards: [
                DeckCard(
                    variantID: card.id,
                    functionalCardID: card.identity.functionalCardID,
                    deckLimitID: card.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 1
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [card])

        XCTAssertTrue(
            issues.contains(
                .invalidTotalCards(
                    current: 1,
                    expected: 60
                )
            )
        )
    }

    func test_execute_reportsTooManyCopiesAggregatedByDeckLimitID() {
        let sut = ValidateDeckUseCase()

        let regular = TestPokemonCardFactory.make(
            id: "por_62",
            name: "Meowth ex",
            cardType: .pokemon,
            setCode: "POR",
            collectorNumber: "62",
            functionalCardID: "tcgl_archetype_meowth_ex_regular",
            deckLimitID: "decklimit_pokemon_meowth-ex"
        )

        let fullArt = TestPokemonCardFactory.make(
            id: "por_107",
            name: "Meowth ex",
            cardType: .pokemon,
            setCode: "POR",
            collectorNumber: "107",
            functionalCardID: "tcgl_archetype_meowth_ex_fullart",
            deckLimitID: "decklimit_pokemon_meowth-ex"
        )

        let deck = Deck(
            name: "Too Many Meowth",
            cards: [
                DeckCard(
                    variantID: regular.id,
                    functionalCardID: regular.identity.functionalCardID,
                    deckLimitID: regular.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 3
                ),
                DeckCard(
                    variantID: fullArt.id,
                    functionalCardID: fullArt.identity.functionalCardID,
                    deckLimitID: fullArt.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 2
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [regular, fullArt])

        XCTAssertTrue(
            issues.contains(
                .tooManyCopies(
                    deckLimitID: "decklimit_pokemon_meowth-ex",
                    quantity: 5,
                    maximum: 4
                )
            )
        )
    }

    func test_execute_allowsMoreThanFourBasicEnergy() {
        let sut = ValidateDeckUseCase()

        let fireEnergy = TestPokemonCardFactory.make(
            id: "sve_2",
            name: "Fire Energy",
            cardType: .energy,
            setCode: "SVE",
            collectorNumber: "2",
            functionalCardID: "tcgl_archetype_fire_energy",
            deckLimitID: "decklimit_energy_fire-energy",
            energyDetails: EnergyDetails(kind: .basic)
        )

        let deck = Deck(
            name: "Basic Energy Deck",
            cards: [
                DeckCard(
                    variantID: fireEnergy.id,
                    functionalCardID: fireEnergy.identity.functionalCardID,
                    deckLimitID: fireEnergy.identity.deckLimitID,
                    section: .energy,
                    quantity: 20
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [fireEnergy])

        XCTAssertFalse(
            issues.contains(
                .tooManyCopies(
                    deckLimitID: "decklimit_energy_fire-energy",
                    quantity: 20,
                    maximum: 4
                )
            )
        )
    }

    func test_execute_reportsTooManyAceSpecCards() {
        let sut = ValidateDeckUseCase()

        let aceSpecEnergy = TestPokemonCardFactory.make(
            id: "tef_162",
            name: "Neo Upper Energy",
            cardType: .energy,
            setCode: "TEF",
            collectorNumber: "162",
            functionalCardID: "tcgl_archetype_neo_upper_energy",
            deckLimitID: "decklimit_energy_neo-upper-energy",
            ruleIdentity: CardRuleIdentity(marks: [.aceSpec]),
            energyDetails: EnergyDetails(kind: .special)
        )

        let aceSpecTool = TestPokemonCardFactory.make(
            id: "tef_152",
            name: "Hero's Cape",
            cardType: .trainer,
            setCode: "TEF",
            collectorNumber: "152",
            functionalCardID: "tcgl_archetype_heros_cape",
            deckLimitID: "decklimit_trainer_hero's-cape",
            ruleIdentity: CardRuleIdentity(marks: [.aceSpec])
        )

        let deck = Deck(
            name: "Too Many ACE SPEC",
            cards: [
                DeckCard(
                    variantID: aceSpecEnergy.id,
                    functionalCardID: aceSpecEnergy.identity.functionalCardID,
                    deckLimitID: aceSpecEnergy.identity.deckLimitID,
                    section: .energy,
                    quantity: 1
                ),
                DeckCard(
                    variantID: aceSpecTool.id,
                    functionalCardID: aceSpecTool.identity.functionalCardID,
                    deckLimitID: aceSpecTool.identity.deckLimitID,
                    section: .trainer,
                    quantity: 1
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [aceSpecEnergy, aceSpecTool])

        XCTAssertTrue(
            issues.contains(
                .tooManyAceSpec(
                    quantity: 2,
                    maximum: 1
                )
            )
        )
    }

    func test_execute_reportsTooManyCopiesForSpecialEnergy() {
        let sut = ValidateDeckUseCase()

        let specialEnergy = TestPokemonCardFactory.make(
            id: "tef_162",
            name: "Neo Upper Energy",
            cardType: .energy,
            setCode: "TEF",
            collectorNumber: "162",
            functionalCardID: "tcgl_archetype_neo_upper_energy",
            deckLimitID: "decklimit_energy_neo-upper-energy",
            energyDetails: EnergyDetails(kind: .special)
        )

        let deck = Deck(
            name: "Too Many Special Energy",
            cards: [
                DeckCard(
                    variantID: specialEnergy.id,
                    functionalCardID: specialEnergy.identity.functionalCardID,
                    deckLimitID: specialEnergy.identity.deckLimitID,
                    section: .energy,
                    quantity: 5
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [specialEnergy])

        XCTAssertTrue(
            issues.contains(
                .tooManyCopies(
                    deckLimitID: "decklimit_energy_neo-upper-energy",
                    quantity: 5,
                    maximum: 4
                )
            )
        )
    }

    func test_execute_reportsTooManyRadiantCards() {
        let sut = ValidateDeckUseCase()

        let radiantOne = TestPokemonCardFactory.make(
            id: "rad_1",
            name: "Radiant Example",
            cardType: .pokemon,
            setCode: "RAD",
            collectorNumber: "1",
            functionalCardID: "functional_radiant_1",
            deckLimitID: "decklimit_pokemon_radiant-example",
            ruleIdentity: CardRuleIdentity(marks: [.radiant])
        )

        let radiantTwo = TestPokemonCardFactory.make(
            id: "rad_2",
            name: "Radiant Example 2",
            cardType: .pokemon,
            setCode: "RAD",
            collectorNumber: "2",
            functionalCardID: "functional_radiant_2",
            deckLimitID: "decklimit_pokemon_radiant-example-2",
            ruleIdentity: CardRuleIdentity(marks: [.radiant])
        )

        let deck = Deck(
            name: "Too Many Radiants",
            cards: [
                DeckCard(
                    variantID: radiantOne.id,
                    functionalCardID: radiantOne.identity.functionalCardID,
                    deckLimitID: radiantOne.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 1
                ),
                DeckCard(
                    variantID: radiantTwo.id,
                    functionalCardID: radiantTwo.identity.functionalCardID,
                    deckLimitID: radiantTwo.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 1
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [radiantOne, radiantTwo])

        XCTAssertTrue(
            issues.contains(
                .tooManyRadiant(
                    quantity: 2,
                    maximum: 1
                )
            )
        )
    }

    func test_execute_reportsUnresolvedVariant() {
        let sut = ValidateDeckUseCase()

        let deck = Deck(
            name: "Unresolved Deck",
            cards: [
                DeckCard(
                    variantID: "missing_variant",
                    functionalCardID: "functional_missing",
                    deckLimitID: "decklimit_missing",
                    section: .pokemon,
                    quantity: 1
                )
            ]
        )

        let issues = sut.execute(deck: deck, catalog: [])

        XCTAssertTrue(
            issues.contains(
                .unresolvedVariant(
                    variantID: "missing_variant"
                )
            )
        )
    }
}
