import Testing
@testable import PokeTrainerLabDomain

struct ExpansionSectionFamilyTests {
    private func set(_ code: String, count: Int, language: CardLanguage = .italian) -> CardSet {
        CardSet(
            id: "\(code)_\(language.identifier)",
            code: code,
            name: code == "30th" ? "30° Anniversario" : "Collezione Classica del 30°",
            abbreviation: "30C",
            language: language,
            recordsCount: count,
            totalCount: count,
            legalStandard: false,
            legalExpanded: false,
            seriesID: "me",
            sortOrder: code == "30th" ? 2 : 1
        )
    }

    private func summary(_ set: CardSet, owned: Int) -> CollectionSetSummary {
        CollectionSetSummary(cardSet: set, ownershipSummary: .init(
            setID: set.id, ownedRegularSlotsCount: owned, totalRegularSlotsCount: set.totalCount,
            ownedMasterVariantsCount: owned, totalMasterVariantsCount: set.totalCount
        ))
    }

    @Test func oneLogicalExpansionRetainsPhysicalSectionIDsAndAddsTotals() throws {
        let main = set("30th", count: 161)
        let classic = set("30th-c", count: 30)
        let otherLanguage = set("30th-c", count: 30, language: .english)
        let groups = CollectionSetSummary.groupedForCatalog([
            summary(main, owned: 100), summary(classic, owned: 20), summary(otherLanguage, owned: 5)
        ])
        #expect(groups.count == 2)
        let combined = try #require(groups.first { $0.id == main.id })
        #expect(combined.cardSet == main)
        #expect(combined.sectionSets == [main, classic])
        #expect(combined.totalCount == 191)
        #expect(combined.ownershipSummary?.ownedRegularSlotsCount == 120)
        #expect(combined.ownershipSummary?.totalMasterVariantsCount == 191)
        #expect(groups.contains { $0.id == otherLanguage.id })
        #expect(ExpansionSectionFamily.sections(for: classic, available: [classic, otherLanguage]) == [classic])
    }

    @Test func searchCollapsesBeforeLimitingButClassicQueryRetainsItsSection() throws {
        let main = set("30th", count: 161), classic = set("30th-c", count: 30)
        let index = FilterCardSetsUseCase.Index(sets: [main, classic])
        let results = try #require(FilterCardSetsUseCase().execute(index: index, query: "30C", limit: 1, groupFamilies: true))
        #expect(results.sets == [main])
        #expect(results.totalCount == 1)
        let classicOnly = try #require(FilterCardSetsUseCase().execute(index: index, query: "classica", limit: 1, groupFamilies: true))
        #expect(classicOnly.sets == [classic])
    }
}
