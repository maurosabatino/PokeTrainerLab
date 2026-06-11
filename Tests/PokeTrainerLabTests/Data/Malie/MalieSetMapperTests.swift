import XCTest
@testable import PokeTrainerLab

final class MalieSetMapperTests: XCTestCase {
    func test_map_extractsSetCodeFromResourcePath() {
        let dto = MalieSetIndexEntryDTO(
            path: "v0.1.9.12/sv8-5.it-IT.json",
            name: "Evoluzioni Prismatiche",
            num: 447,
            hash: "hash-it",
            abbr: "PRE"
        )

        let set = MalieSetMapper.map(
            dto,
            language: CardLanguage(identifier: "it-IT")
        )

        XCTAssertEqual(set.id, "sv8-5_it-IT")
        XCTAssertEqual(set.code, "sv8-5")
        XCTAssertEqual(set.name, "Evoluzioni Prismatiche")
        XCTAssertEqual(set.abbreviation, "PRE")
        XCTAssertEqual(set.language.identifier, "it-IT")
        XCTAssertEqual(set.recordsCount, 447)
        XCTAssertEqual(set.resourcePath, "v0.1.9.12/sv8-5.it-IT.json")
        XCTAssertEqual(set.hash, "hash-it")
    }

    func test_map_keepsFileNameWhenLanguageSuffixDoesNotMatch() {
        let dto = MalieSetIndexEntryDTO(
            path: "v0.1.9.12/custom-set.json",
            name: "Custom Set",
            num: 10,
            hash: "hash-custom",
            abbr: "CUS"
        )

        let set = MalieSetMapper.map(
            dto,
            language: CardLanguage(identifier: "it-IT")
        )

        XCTAssertEqual(set.code, "custom-set")
    }

    func test_map_sanitizesHTMLLikeSetName() {
        let dto = MalieSetIndexEntryDTO(
            path: "v0.1.9.12/me3.it-IT.json",
            name: "<i>Megaevoluzione - Equilibrio Perfetto</i>",
            num: 203,
            hash: "hash-me3",
            abbr: "POR"
        )

        let set = MalieSetMapper.map(
            dto,
            language: CardLanguage(identifier: "it-IT")
        )

        XCTAssertEqual(set.name, "Megaevoluzione - Equilibrio Perfetto")
    }
}
