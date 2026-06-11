import XCTest
@testable import PokeTrainerLab

final class CardFoilTests: XCTestCase {
    func test_reverseFoilHelpers() {
        let foil = CardFoil(
            type: "FLAT_SILVER",
            mask: "REVERSE"
        )

        XCTAssertTrue(foil.isFoil)
        XCTAssertTrue(foil.isReverse)
        XCTAssertFalse(foil.isEtched)
        XCTAssertFalse(foil.isRainbow)
        XCTAssertFalse(foil.isAceFoil)
    }

    func test_etchedFoilHelpers() {
        let foil = CardFoil(
            type: "RAINBOW",
            mask: "ETCHED"
        )

        XCTAssertTrue(foil.isEtched)
        XCTAssertTrue(foil.isRainbow)
    }

    func test_aceFoilHelpers() {
        let foil = CardFoil(
            type: "ACE_FOIL",
            mask: nil
        )

        XCTAssertTrue(foil.isAceFoil)
    }
}
