import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class CatalogSnapshotReaderTests {
    @Test
    func testReadCompatibleSetAndQuarantineOrphan() throws {
        let reader = try CatalogSnapshotReader.bundled()
        let contents = try #require(try reader.readSet(code: "me06", language: CardLanguage(identifier: "it-IT")))
        #expect(!(contents.cards.isEmpty))
        #expect((contents.set.code) == "me06")
        #expect(contents.cards.allSatisfy { $0.language.identifier == "it-IT" && $0.setCode == "me06" })
        #expect((contents.cards.first { $0.images.front != nil }) != nil)
        #expect((try reader.readSet(code: "ex7", language: CardLanguage(identifier: "it-IT"))) == nil)
        #expect(!(try reader.readSeries().isEmpty))
    }

    @Test
    func testHistoricalFairyTypeAndAttackSurviveSnapshotMapping() throws {
        let reader = try CatalogSnapshotReader.bundled()
        let contents = try #require(try reader.readSet(code: "SM8b", language: CardLanguage(identifier: "ja-JP")))
        #expect(contents.cards.contains { $0.pokemonDetails?.types.contains(.fairy) == true })
        #expect(contents.cards.contains { card in
            card.rules.contains { rule in
                guard case let .attack(attack) = rule else { return false }
                return attack.cost.contains(.fairy)
            }
        })
        #expect(!(reader.manifest.completeGlobalCatalog))
    }
}
