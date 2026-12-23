import Foundation
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class BundledPocketCatalogRepositoryTests {
    @Test
    func testCompleteVersionedRosterHasDistinctDigitalIdentities() async throws {
        let catalog = try await BundledPocketCatalogRepository().catalog()
        #expect((catalog.schemaVersion) == 1)
        #expect((catalog.sets.count) == 28)
        #expect((catalog.sets.reduce(0) { $0 + $1.cards.count }) == 4723)
        #expect((Set(catalog.sets.map(\.code)).count) == 28)
        for set in catalog.sets {
            #expect((Set(set.cards.map(\.number)).count) == (set.cards.count), Comment(rawValue: set.code))
            #expect((set.cards.map(\.number)) == (set.cards.map(\.number).sorted()), Comment(rawValue: set.code))
            #expect(set.cards.allSatisfy { !$0.imageCandidates.isEmpty }, Comment(rawValue: set.code))
        }
        let c2 = try #require(catalog.sets.first { $0.code == "C2" })
        #expect((c2.cards.map(\.number)) == Array(1...132))
        #expect((c2.cards.first?.englishName) == "Oddish")
        #expect((c2.cards.last?.englishName) == "Jirachi")
        #expect((c2.cards.first?.localizedImage) == nil)
        #expect((c2.cards.first?.englishImage?.host) == "cdn.pokemon-tcg.exchange")
        #expect((catalog.sets.first { $0.code == "P-C" }?.cards.count) == 27)
    }

    @Test
    func testSetBrandingUsesExactSetLogosAndNotCardArtwork() async throws {
        let catalog = try await BundledPocketCatalogRepository().catalog()
        let logos = catalog.sets.flatMap(\.logoCandidates)
        #expect(logos.count == catalog.sets.count * 2)
        #expect(Set(logos).count == logos.count)
        for set in catalog.sets {
            let sourceCode = set.isPromo ? "PROMO-" + set.code.dropFirst(2) : set.code
            let italian = try #require(set.localizedLogo)
            let english = try #require(set.englishLogo)
            #expect(italian.lastPathComponent == "LOGO_expansion_\(sourceCode)_it_IT.webp")
            #expect(english.lastPathComponent == "LOGO_expansion_\(sourceCode)_en_US.webp")
            #expect(italian.host == "raw.githubusercontent.com")
            #expect(set.logoCandidates == [italian, english])
            #expect(!set.cards.flatMap(\.imageCandidates).contains(italian))
        }
    }

    @Test
    func testSectionsPreserveSeriesAndSpecialSetWhenFiltering() async throws {
        let catalog = try await BundledPocketCatalogRepository().catalog()
        let sections = catalog.sections()
        #expect(sections.map(\.series) == ["C", "B", "A"])
        #expect(sections.first?.sets.map(\.code) == ["C2", "C1", "SP1", "P-C"])
        #expect(sections.map { $0.sets.count } == [4, 12, 12])
        #expect(Set(sections.flatMap(\.sets).map(\.code)) == Set(catalog.sets.map(\.code)))
        #expect(sections.allSatisfy { $0.sets.last?.isPromo == true })
        let special = catalog.sections(search: "SP1")
        #expect(special.map(\.series) == ["C"])
        #expect(special.first?.sets.map(\.code) == ["SP1"])
        #expect(catalog.sections(search: "Geni Supremi").first?.series == "A")
        #expect(catalog.sections(search: "nonexistent").isEmpty)
        for section in catalog.sections(sortByName: true) {
            let names = section.sets.map(\.name)
            #expect(names == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        }
    }
}
