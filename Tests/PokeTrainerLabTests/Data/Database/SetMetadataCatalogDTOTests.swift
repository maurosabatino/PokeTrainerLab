import XCTest
@testable import PokeTrainerLab

final class SetMetadataCatalogDTOTests: XCTestCase {
    func test_decode_parsesVersionAndSeriesCount() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "sets_metadata", withExtension: "json"))
        let data = try Data(contentsOf: url)
        let catalog = try JSONDecoder().decode(SetMetadataCatalogDTO.self, from: data)

        XCTAssertEqual(catalog.version, 1)
        XCTAssertEqual(catalog.series.count, 13)
    }

    func test_decode_parsesTotalSetCount() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "sets_metadata", withExtension: "json"))
        let data = try Data(contentsOf: url)
        let catalog = try JSONDecoder().decode(SetMetadataCatalogDTO.self, from: data)

        let totalSets = catalog.series.map(\.sets.count).reduce(0, +)
        XCTAssertEqual(totalSets, 114)
    }

    func test_decode_parsesKnownSet() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "sets_metadata", withExtension: "json"))
        let data = try Data(contentsOf: url)
        let catalog = try JSONDecoder().decode(SetMetadataCatalogDTO.self, from: data)

        let allSets = catalog.series.flatMap(\.sets)
        let sv10 = try XCTUnwrap(allSets.first { $0.malieCode == "sv10" })

        XCTAssertEqual(sv10.abbr, "DRI")
        XCTAssertEqual(sv10.mainSetCount, 236)
        XCTAssertFalse(sv10.isPrerelease)

        let itLanguage = try XCTUnwrap(sv10.languages["it-IT"])
        XCTAssertEqual(itLanguage.name, "Rivali Predestinati")
    }

    func test_decode_seriesNamesContainLocalizations() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "sets_metadata", withExtension: "json"))
        let data = try Data(contentsOf: url)
        let catalog = try JSONDecoder().decode(SetMetadataCatalogDTO.self, from: data)

        let scarletViolet = try XCTUnwrap(catalog.series.first { $0.id == "scarlet_violet" })
        XCTAssertEqual(scarletViolet.names["it-IT"], "Scarlatto e Violetto")
        XCTAssertEqual(scarletViolet.names["en-US"], "Scarlet & Violet")
    }
}
