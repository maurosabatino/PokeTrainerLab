import Testing
@testable import PokeTrainerLabDomain

struct CardPrintingGroupTests {
    private func printing(
        _ set: String, _ number: String, _ finish: String,
        language: CardLanguage = .italian, deck: String = "decklimit_pokemon_lunatone"
    ) -> PokemonCard {
        TestCardFactory.make(.init(
            id: "\(set)-\(number)_\(language.identifier)__\(finish)",
            name: "Lunatone",
            setCode: set,
            collectorNumberFull: number,
            collectorNumberNumerator: number,
            deckLimitID: deck,
            foil: .init(type: finish),
            language: language,
            archetypeID: "0xaab34b68"
        ))
    }

    @Test func threeReprintsContainOnlyTheirOwnVariants() {
        let megHolo = printing("me01", "074", "holo")
        let megReverse = printing("me01", "074", "reverse")
        let ascHolo = printing("me02.5", "105", "holo")
        let ascBall = printing("me02.5", "105", "reverse+foil-duskball")
        let mep = printing("mep", "004", "holo+stamp-set-logo")
        let staff = printing("mep", "004", "holo+stamp-set-logo+stamp-staff")
        let input = [megReverse, ascBall, mep, megHolo, ascHolo, staff, megHolo]
        let groups = CardPrintingGroup.grouped(input)
        #expect(groups.map(\.id.setCode) == ["me01", "me02.5", "mep"])
        #expect(groups.map(\.variants.count) == [2, 2, 2])
        #expect(groups[0].representativeCard == megHolo)
        #expect(groups[1].representativeCard == ascHolo)
        #expect(Set(groups.flatMap(\.variants).map(\.id)) == Set(input.map(\.id)))
        #expect(FindCatalogPrintingsUseCase.isSamePhysicalPrinting(megReverse, megHolo))
        #expect(!FindCatalogPrintingsUseCase.isSamePhysicalPrinting(megHolo, ascHolo))
    }

    @Test func separatesCatalogNumbersLanguagesAndConflictingDeckIdentities() {
        let physical = printing("me01", "074", "holo")
        let otherNumber = printing("me01", "075", "holo")
        let translation = printing("me01", "074", "holo", language: .english)
        let unrelated = printing("me01", "074", "reverse", deck: "other")
        let missing1 = printing("unknown", "", "holo")
        let missing2 = printing("unknown", "", "reverse")
        let groups = CardPrintingGroup.grouped([physical, otherNumber, translation, unrelated, missing1, missing2])
        #expect(groups.count == 6)
        #expect(groups.allSatisfy { $0.variants.count == 1 })
    }
}
