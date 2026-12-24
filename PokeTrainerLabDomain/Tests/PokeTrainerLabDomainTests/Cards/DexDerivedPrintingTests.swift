import Foundation
import Testing
@testable import PokeTrainerLabDomain

struct DexDerivedPrintingTests {
    @Test(arguments: ["Holo", "Poké Ball Holo", "Play! Pokémon", "Expansion Stamp"])
    func roundTripsLegacyIdentifierWithoutGuessing(_ label: String) throws {
        let base = TestCardFactory.make(.init(id: "set-base_it-IT", name: "Test", language: .italian))
        let original = DexDerivedPrinting.make(from: base, finish: label)
        let parsed = try #require(DexDerivedPrinting(variantID: original.id))
        let rebuilt = try #require(parsed.materialize(from: base))
        #expect(rebuilt.id == original.id)
        #expect(rebuilt.identity == original.identity)
        #expect(rebuilt.foil?.normalizedType == original.foil?.normalizedType)
        #expect(rebuilt.images.foil == nil)
        #expect(rebuilt.images.etch == nil)
        let wrong = TestCardFactory.make(.init(id: "different_it-IT", name: "Different", language: .italian))
        #expect(parsed.materialize(from: wrong) == nil)
    }

    @Test func rejectsInvalidIDs() {
        for id in ["base", "base__dex_", "base__dex_f", "base__dex_gg", "base__dex_00", "base__dex_ff", "base__dex_61__dex_62"] {
            #expect(DexDerivedPrinting(variantID: id) == nil)
        }
    }
}
