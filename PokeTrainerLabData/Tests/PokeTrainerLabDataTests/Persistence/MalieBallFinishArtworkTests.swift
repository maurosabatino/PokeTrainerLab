import Foundation
import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

final class MalieBallFinishArtworkTests: XCTestCase {
    let sourceFront = URL(string: "https://assets.tcgdex.net/it/sv/sv08.5/044/high.webp")

    func testRealBallVariantsUseMatchingFrontAndDistinctEtchLayers() throws {
        let poke = try XCTUnwrap(MalieBallFinishArtwork.images(for: sample(foil: "reverse+foil-poké-ball")))
        let master = try XCTUnwrap(MalieBallFinishArtwork.images(for: sample(foil: "reverse+foil-master-ball")))
        XCTAssertEqual(poke.front, master.front)
        XCTAssertNotEqual(poke.foil, master.foil)
        XCTAssertNotEqual(poke.etch, master.etch)
        XCTAssertEqual(poke.etch?.lastPathComponent, "sv8-5_it_044_sph.etch.png")
        XCTAssertEqual(master.etch?.lastPathComponent, "sv8-5_it_044_mph.etch.png")
        XCTAssertEqual(master.front?.lastPathComponent, "sv8-5_it_044_std.png")
    }

    func testOrdinaryReverseAndUnverifiedVariantsDoNotBorrowAnyArt() {
        for foil in ["reverse", "holo", "reverse+foil-master-ball+stamp-league", "reverse+foil-poke-ball+size-jumbo"] {
            XCTAssertNil(MalieBallFinishArtwork.images(for: sample(foil: foil)))
        }
        XCTAssertNil(MalieBallFinishArtwork.images(for: sample(foil: "reverse+foil-poke-ball", language: .japanese)))
        XCTAssertNil(MalieBallFinishArtwork.images(for: sample(foil: "reverse+foil-poke-ball", number: "888")))
        XCTAssertNil(MalieBallFinishArtwork.images(for: sample(foil: "reverse+foil-poke-ball", archetype: "other")))
        XCTAssertNil(MalieBallFinishArtwork.images(for: sample(foil: "reverse+foil-poke-ball", deckLimit: "unknown")))
    }

    func testUsesTheRequestedLanguageWithoutRewritingTheCard() throws {
        let card = sample(foil: "reverse+foil-pokeball", language: .english, archetype: nil)
        let images = try XCTUnwrap(MalieBallFinishArtwork.images(for: card))
        XCTAssertEqual(images.etch?.lastPathComponent, "sv8-5_en_044_sph.etch.png")
        XCTAssertEqual(card.images.front, sourceFront)
        XCTAssertNil(card.images.etch)
        XCTAssertEqual(card.identity.variantID, "sv08.5-044_en-US__reverse+foil-pokeball")
    }

    private func sample(
        foil: String,
        language: CardLanguage = .appDefault,
        number: String = "044",
        archetype: String? = "0x4610268d",
        deckLimit: String = "decklimit_pokemon_munkidori"
    ) -> CardSummary {
        let id = "sv08.5-\(number)_\(language.identifier)__\(foil)"
        return CardSummary(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: "munkidori", deckLimitID: deckLimit,
                localizedNameKey: "munkidori", archetypeID: archetype
            ),
            name: "Munkidori", cardType: .pokemon, language: language, setCode: "sv08.5",
            collectorNumber: CollectorNumber(full: number, numerator: number, denominator: "", numeric: Int(number)),
            foil: CardFoil(type: foil), sourceProvider: .tcgDex, images: CardImages(front: sourceFront)
        )
    }
}
