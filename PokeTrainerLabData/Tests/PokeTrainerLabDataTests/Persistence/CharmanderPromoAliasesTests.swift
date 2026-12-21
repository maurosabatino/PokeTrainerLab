import Foundation
import GRDB
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class CharmanderPromoAliasesTests: XCTestCase {
    private let italian = CardLanguage.appDefault

    private func printing(
        number: String = "038", suffix: String = "", foil: String = "holo", differentArt: Bool = false
    ) -> PokemonCard {
        let id = "mep-\(number)_it-IT\(suffix)"
        let file = differentArt ? "product-photo" : "high"
        return PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: "charmander", deckLimitID: "charmander", localizedNameKey: "charmander"
            ),
            name: "Charmander", cardType: .pokemon, language: italian,
            setCode: "mep", setAbbreviation: "MEP",
            collectorNumber: CollectorNumber(full: number, numerator: number, denominator: "", numeric: Int(number)),
            foil: CardFoil(type: foil), sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: URL(string: "https://assets.tcgdex.net/en/me/mep/\(number)/\(file).webp"))
        )
    }

    func testRefreshConsolidatesOnlyExactHolofoilAliasAndPreservesSavedID() async throws {
        let db = try AppDatabase.inMemory()
        let repo = try XCTUnwrap(db.cardRepository as? GRDBCardRepository)
        let primary = printing()
        let phantom = printing(suffix: "__dex_686f6c6f666f696c", foil: "Holofoil")
        let distinct = printing(suffix: "__dex_686f6c6f", foil: "Holo", differentArt: true)
        let otherPromo = printing(number: "039", suffix: "__dex_686f6c6f666f696c", foil: "Holofoil")
        let event = printing(suffix: "__holo+stamp-league", foil: "holo+stamp-league")
        try await repo.upsert([phantom, distinct, otherPromo, event])
        try await db.cardOwnershipRepository.saveAll([
            CardOwnership(variantID: phantom.id, copiesByLanguage: [italian.identifier: 2, CardLanguage.english.identifier: 3]),
            CardOwnership(variantID: distinct.id, copiesCount: 1)
        ])

        for _ in 0..<2 { try await repo.upsert([primary]) }
        let printings = try await FindCatalogPrintingsUseCase().execute(for: primary, in: repo)
        XCTAssertEqual(Set(printings.map(\.id)), Set([primary.id, distinct.id, otherPromo.id, event.id]))
        let oldLink = try await repo.cardForBrowsing(id: phantom.id, language: italian)
        XCTAssertEqual(oldLink.id, primary.id)
        let exactSavedReference = try await repo.card(id: phantom.id, language: italian)
        XCTAssertEqual(exactSavedReference.id, phantom.id)
        let distinctBrowsing = try await repo.cardForBrowsing(id: distinct.id, language: italian)
        XCTAssertEqual(distinctBrowsing.id, distinct.id)
        let owned = try await db.cardOwnershipRepository.ownerships().dictionaryByVariantID()
        XCTAssertEqual(owned[primary.id]?.copiesByLanguage, [italian.identifier: 2, CardLanguage.english.identifier: 3])
        XCTAssertNil(owned[phantom.id])
        XCTAssertEqual(owned[distinct.id]?.copiesCount, 1)
    }
}
