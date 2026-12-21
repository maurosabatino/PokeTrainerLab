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

    func testPokemonKeepsSameSetScopeEvenWithSameNameAndIdentity() async throws {
        let current = TestCardFactory.make(.init(id: "a-1", setCode: "a"))
        let alternate = TestCardFactory.make(.init(id: "a-2", setCode: "a"))
        let otherSet = TestCardFactory.make(.init(id: "b-1", setCode: "b"))
        let repository = InMemoryCardRepository(cards: [current, alternate, otherSet])

        let result = try await FindCatalogPrintingsUseCase().execute(for: current, in: repository)
        XCTAssertEqual(Set(result.map(\.id)), Set([current.id, alternate.id]))
    }
}
