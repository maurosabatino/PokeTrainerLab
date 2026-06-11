import XCTest
@testable import PokeTrainerLab

final class MalieCollectorNumberDTOTests: XCTestCase {
    func test_decode_allowsMissingDenominator() throws {
        let json = """
        {
          "full": "005",
          "numerator": "005",
          "numeric": 5
        }
        """

        let dto = try JSONDecoder().decode(
            MalieCollectorNumberDTO.self,
            from: Data(json.utf8)
        )

        XCTAssertEqual(dto.full, "005")
        XCTAssertEqual(dto.numerator, "005")
        XCTAssertNil(dto.denominator)
        XCTAssertEqual(dto.numeric, 5)
    }
}
