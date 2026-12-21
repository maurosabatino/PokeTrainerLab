import XCTest
@testable import PokeTrainerLabDomain

final class FindCatalogPrintingsUseCaseTests: XCTestCase {
    func testBossOrdersAcrossSetsAndCharacterSubtitles() async throws {
        let current = TestCardFactory.make(.init(id: "me01-114", name: "Ordini del Capo", cardType: .trainer,
            setCode: "me01", deckLimitID: "decklimit_trainer_boss's-orders", language: .appDefault))
        let paldea = TestCardFactory.make(.init(id: "sv02-265", name: "Ordini del Capo", cardType: .trainer,
            setCode: "sv02", deckLimitID: "decklimit_trainer_boss's-orders", language: .appDefault))
        let giovanni = TestCardFactory.make(.init(id: "swsh2-189", name: "Ordini del Capo", cardType: .trainer,
            setCode: "swsh2", deckLimitID: "decklimit_trainer_boss's-orders-(giovanni)", language: .appDefault))
        let english = TestCardFactory.make(.init(id: "swsh2-189-en", name: "Boss's Orders", cardType: .trainer,
            setCode: "swsh2", deckLimitID: "decklimit_trainer_boss's-orders-(giovanni)", language: .english))
        let repository = InMemoryCardRepository(cards: [current, paldea, giovanni, english])

        for source in [current, giovanni] {
            let result = try await FindCatalogPrintingsUseCase().execute(for: source, in: repository)
            XCTAssertEqual(Set(result.map(\.id)), Set([current.id, paldea.id, giovanni.id]))
        }
    }

    func testProfessorOakHistoricalCardIsNotProfessorsResearch() async throws {
        let current = TestCardFactory.make(.init(id: "sv01-189", cardType: .trainer,
            deckLimitID: "decklimit_trainer_professor's-research"))
        let alternate = TestCardFactory.make(.init(id: "swsh1-178", cardType: .trainer,
            deckLimitID: "decklimit_trainer_professor's-research-(professor-magnolia)"))
        let different = TestCardFactory.make(.init(id: "ecard-149", cardType: .trainer,
            deckLimitID: "decklimit_trainer_professor-oak's-research"))
        let repository = InMemoryCardRepository(cards: [current, alternate, different])

        let result = try await FindCatalogPrintingsUseCase().execute(for: current, in: repository)
        XCTAssertEqual(Set(result.map(\.id)), Set([current.id, alternate.id]))
    }

    func testBasicEnergyAliasesDoNotMixTypesOrSpecialEnergy() async throws {
        let current = TestCardFactory.make(.init(id: "mee-003", cardType: .energy,
            deckLimitID: "decklimit_energy_basic-fire-energy", energyKind: .basic))
        let otherFire = TestCardFactory.make(.init(id: "sve-002", cardType: .energy,
            deckLimitID: "decklimit_energy_fire-energy", energyKind: .basic))
        let water = TestCardFactory.make(.init(id: "sve-003", cardType: .energy,
            deckLimitID: "decklimit_energy_water-energy", energyKind: .basic))
        let special = TestCardFactory.make(.init(id: "swsh3-174", cardType: .energy,
            deckLimitID: "decklimit_energy_heat-fire-energy", energyKind: .special))
        let repository = InMemoryCardRepository(cards: [current, otherFire, water, special])

        let result = try await FindCatalogPrintingsUseCase().execute(for: current, in: repository)
        XCTAssertEqual(Set(result.map(\.id)), Set([current.id, otherFire.id]))
    }

    func testExactPhysicalVariantsRemainAvailableWithoutCompleteGameplay() async throws {
        let current = TestCardFactory.make(.init(id: "a-1", setCode: "a"))
        let alternate = TestCardFactory.make(.init(id: "a-2", setCode: "a"))
        let otherSet = TestCardFactory.make(.init(id: "b-1", setCode: "b"))
        let repository = InMemoryCardRepository(cards: [current, alternate, otherSet])

        let result = try await FindCatalogPrintingsUseCase().execute(for: current, in: repository)
        XCTAssertEqual(Set(result.map(\.id)), Set([current.id, alternate.id]))
    }

    func testVerifiedMunkidoriCollectsBothSetsFromAnOlderCatalog() async throws {
        let oldTWM = pokemon("sv06", "095", family: "munkidori", knownResistance: nil)
        let oldSFA = pokemon("sv06.5", "072", family: "munkidori", knownResistance: nil)
        let different = pokemon("future", "010", family: "munkidori", attackText: "A different effect.")
        let repository = InMemoryCardRepository(cards: [oldTWM, oldSFA, different])
        for card in [oldTWM, oldSFA] {
            let printings = try await FindCatalogPrintingsUseCase().execute(for: card, in: repository)
            XCTAssertEqual(Set(printings.map(\.id)), [oldTWM.id, oldSFA.id])
        }
    }

    func testVerifiedFezandipitiLegacyAndFreshPrintingsCoexist() async throws {
        let asc = pokemon("me02.5", "142", family: "fezandipiti-ex", knownResistance: nil)
        let ascAlt = pokemon("me02.5", "288", family: "fezandipiti-ex", knownResistance: [])
        let sfa = pokemon("sv06.5", "038", family: "fezandipiti-ex", knownResistance: nil)
        let sfaAlt = pokemon("sv06.5", "084", family: "fezandipiti-ex", knownResistance: [])
        let cards = [asc, ascAlt, sfa, sfaAlt]
        let repository = InMemoryCardRepository(cards: cards)
        let printings = try await FindCatalogPrintingsUseCase().execute(for: asc, in: repository)
        XCTAssertEqual(Set(printings.map(\.id)), Set(cards.map(\.id)))
    }

    func testSameNameDoesNotBypassAnyBattleFieldOrMissingEvidence() async throws {
        let current = pokemon("a", "001", from: "Dreepy", stage: "Stage 1")
        let positive = pokemon("b", "002", from: "Dreepy", stage: "Stage 1")
        let otherCards = [
            pokemon("a", "003", from: "Dreepy", stage: "Stage 1", hp: 140),
            pokemon("a", "004", from: "Other", stage: "Stage 1"),
            pokemon("b", "005", from: "Dreepy", stage: "Stage 2"),
            pokemon("b", "006", from: "Dreepy", stage: "Stage 1", attackText: "Different damage targets."),
            pokemon("b", "007", from: "Dreepy", stage: "Stage 1", abilityText: "Draw 3 cards."),
            pokemon("b", "008", from: "Dreepy", stage: "Stage 1", knownResistance: nil),
            pokemon("b", "009", from: "Dreepy", stage: "Stage 1", knownResistance: [
                CardWeakness(types: [.fighting], operatorSymbol: "-", amount: 30)
            ]),
            pokemon("b", "010", from: "Dreepy", stage: "Stage 1", cost: [.darkness]),
            pokemon("b", "011", from: "Dreepy", stage: "Stage 1", damage: "60×"),
            pokemon("b", "012", from: "Dreepy", stage: "Stage 1", retreat: 2),
            pokemon("b", "013", from: "Dreepy", stage: "Stage 1", type: .darkness),
            pokemon("b", "014", from: "Dreepy", stage: "Stage 1", weakness: .fighting),
            pokemon("b", "015", from: "Dreepy", stage: "Stage 1", language: .english)
        ]
        let repository = InMemoryCardRepository(cards: [current, positive] + otherCards)
        let printings = try await FindCatalogPrintingsUseCase().execute(for: current, in: repository)
        XCTAssertEqual(Set(printings.map(\.id)), [current.id, positive.id])
    }

    func testLegacyPokemonDetailsDecodesWithoutInventingResistance() throws {
        let json = Data(#"{"stage":"Basic","hp":110,"types":["psychic"]}"#.utf8)
        let old = try JSONDecoder().decode(PokemonDetails.self, from: json)
        XCTAssertNil(old.resistances)
        XCTAssertNil(old.evolvesFrom)
        let new = PokemonDetails(
            stage: "Stage 1", hp: 110, types: [.psychic], evolvesFrom: "Dreepy",
            resistances: [CardWeakness(types: [.fighting], operatorSymbol: "-", amount: 30)]
        )
        let decoded = try JSONDecoder().decode(PokemonDetails.self, from: JSONEncoder().encode(new))
        XCTAssertEqual(decoded.withDexIDs([885]).resistances, new.resistances)
        XCTAssertEqual(decoded.withDexIDs([885]).evolvesFrom, "Dreepy")
    }

    private func pokemon(
        _ set: String, _ number: String, family: String = "fixture",
        from: String? = nil, stage: String = "Basic", hp: Int = 110,
        attackText: String = "The defending Pokémon is Confused.", abilityText: String = "Draw 2 cards.",
        knownResistance: [CardWeakness]? = [], cost: [EnergyType] = [.psychic], damage: String = "60",
        retreat: Int = 1, type: EnergyType = .psychic, weakness: EnergyType = .darkness,
        language: CardLanguage = .appDefault
    ) -> PokemonCard {
        let id = "\(set)-\(number)_\(language.identifier)"
        return PokemonCard(
            id: id, identity: CardIdentity(
                variantID: id, functionalCardID: "different-for-\(set)", deckLimitID: "decklimit_pokemon_\(family)",
                localizedNameKey: family
            ),
            name: family, cardType: .pokemon, language: language, setCode: set,
            regulationMark: set == "b" ? "J" : "H",
            collectorNumber: CollectorNumber(full: "\(number)/100", numerator: number, denominator: "100", numeric: Int(number)),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil),
            pokemonDetails: PokemonDetails(
                stage: stage, hp: hp, types: [type],
                weakness: CardWeakness(types: [weakness], operatorSymbol: "×", amount: 2), retreatCost: retreat,
                evolvesFrom: from, resistances: knownResistance
            ),
            rules: [
                .attack(CardAttack(name: "Mind Bend", text: attackText, cost: cost,
                                   damage: CardDamage(amount: Int(damage), rawValue: damage))),
                .ability(CardAbility(name: "Adrena-Brain", text: abilityText))
            ]
        )
    }
}
