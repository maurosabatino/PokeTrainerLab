import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class CatalogAuditTests {
    @Test
    func testStatusDistinguishesUnavailableProviderAndGenuineMissingArtwork() {
        #expect((CatalogAuditReport.artworkStatus(attempts: [.missing, .inconclusive])) == .inconclusive)
        #expect((CatalogAuditReport.artworkStatus(attempts: [.missing, .available])) == .available)
        #expect((CatalogAuditReport.artworkStatus(attempts: [.missing, .missing])) == .missing)
        #expect((CatalogAuditReport.artworkStatus(attempts: [.invalidImage, .missing])) == .invalidImage)
        #expect((CatalogAuditReport.artworkStatus(attempts: [])) == .missingReference)
    }

    @Test
    func testStructuralCountsDoNotConfuseFinishRowsWithCollectorPositions() {
        let normal = TestCardFactory.make(.init(id: "first", setCode: "sv01", collectorNumberNumerator: "001"))
        let reverse = TestCardFactory.make(.init(id: "second", setCode: "sv01", collectorNumberNumerator: "1",
                                                 foil: CardFoil(type: "reverse")))
        let populated = CardSet(id: "sv01", code: "sv01", name: "Fixture", abbreviation: "SVI", language: .english,
                                recordsCount: 2, totalCount: 2, seriesID: "sv", sortOrder: 0)
        let empty = CardSet(id: "other", code: "other", name: "Other", abbreviation: "O", language: .english,
                            recordsCount: 10, seriesID: "sv", sortOrder: 1)
        let report = CatalogAuditReport(cards: [CardSummary(card: normal), CardSummary(card: reverse)],
                                        sets: [populated, empty], ownership: [CardOwnership(variantID: "first", copiesCount: 4)])
        #expect((report.sets.first(where: { $0.code == "sv01" })?.printings) == 1)
        #expect((report.sets.first(where: { $0.code == "sv01" })?.variants) == 2)
        #expect((report.sets.first(where: { $0.code == "other" })?.printings) == 0)
        #expect((report.ownedCopies) == 4)
        #expect((report.assets.filter { $0.kind == "card" }.count) == 2)
        #expect(report.assets.filter { $0.kind == "card" }.allSatisfy { $0.status == .missingReference })
    }
}
