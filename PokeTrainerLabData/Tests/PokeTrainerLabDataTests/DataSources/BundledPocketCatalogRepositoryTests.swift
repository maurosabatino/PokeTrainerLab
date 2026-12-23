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
}
