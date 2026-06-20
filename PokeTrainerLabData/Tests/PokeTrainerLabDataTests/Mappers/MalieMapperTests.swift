import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

final class MalieMapperTests: XCTestCase {
    private let decoder = JSONDecoder()
    private let english = CardLanguage.english
    private let italian = CardLanguage(identifier: "it-IT")

    func test_mapSets_filtersByLanguage() throws {
        let data = try FixtureLoader.data("malie_index")
        let index = try decoder.decode(MalieSetIndexDTO.self, from: data)
        let italianSets = MalieMapper.mapSets(from: index, language: italian)
        XCTAssertEqual(italianSets.count, 1)
        let sv10 = try XCTUnwrap(italianSets.first)
        XCTAssertEqual(sv10.code, "sv10")
        XCTAssertEqual(sv10.name, "Rivali Predestinati")
        XCTAssertEqual(sv10.language, italian)
        XCTAssertEqual(sv10.seriesID, "sv")
    }

    func test_mapSeries_isInferredFromSetCodes() throws {
        let index = try decoder.decode(
            MalieSetIndexDTO.self, from: FixtureLoader.data("malie_index")
        )
        let series = MalieMapper.mapSeries(from: index)
        XCTAssertTrue(series.contains { $0.id == "sv" })
    }

    func test_mapCards_englishAndItalianShareCanonicalIdentity() throws {
        let englishCards = try decoder.decode(
            [MalieCardDTO].self, from: FixtureLoader.data("malie_set_sv10_en")
        )
        let italianCards = try decoder.decode(
            [MalieCardDTO].self, from: FixtureLoader.data("malie_set_sv10_it")
        )
        let englishMapped = MalieMapper.mapCards(
            englishCards: englishCards, localizedCards: englishCards,
            language: english, setCode: "sv10", setAbbreviation: "DRI"
        )
        let italianMapped = MalieMapper.mapCards(
            englishCards: englishCards, localizedCards: italianCards,
            language: italian, setCode: "sv10", setAbbreviation: "DRI"
        )
        XCTAssertEqual(englishMapped.count, italianMapped.count)
        let englishBulbasaur = try XCTUnwrap(englishMapped.first { $0.name == "Bulbasaur" })
        let italianBulbasaur = try XCTUnwrap(italianMapped.first { $0.identity.deckLimitID == englishBulbasaur.identity.deckLimitID })
        XCTAssertNotEqual(englishBulbasaur.id, italianBulbasaur.id)
        XCTAssertEqual(englishBulbasaur.identity.functionalCardID, italianBulbasaur.identity.functionalCardID)
        XCTAssertEqual(italianBulbasaur.language, italian)
    }

    func test_mapCards_skipsCardsWithoutEnglish() throws {
        let italianCards = try decoder.decode(
            [MalieCardDTO].self, from: FixtureLoader.data("malie_set_sv10_it")
        )
        // No English payload at all → mapper drops every card to keep canonical
        // identity grounded.
        let mapped = MalieMapper.mapCards(
            englishCards: [], localizedCards: italianCards,
            language: italian, setCode: "sv10", setAbbreviation: "DRI"
        )
        XCTAssertTrue(mapped.isEmpty)
    }

    func test_normalizeLanguage_collapsesRegionTags() {
        XCTAssertEqual(MalieMapper.normalizeLanguage("en-US"), "en-US")
        XCTAssertEqual(MalieMapper.normalizeLanguage("IT-IT"), "it-IT")
        XCTAssertEqual(MalieMapper.normalizeLanguage("pt-BR"), "pt-BR")
        XCTAssertEqual(MalieMapper.normalizeLanguage("xx"), "xx")
    }

    func test_extractSetCode_handlesVersionedPath() {
        XCTAssertEqual(MalieMapper.extractSetCode(fromPath: "v0.1.9.12/sv10.it-IT.json"), "sv10")
        XCTAssertEqual(MalieMapper.extractSetCode(fromPath: "v1/swsh1.en-US.json"), "swsh1")
        XCTAssertEqual(MalieMapper.extractSetCode(fromPath: "noslashes.json"), "noslashes")
    }

    func test_resolveCardType_fallsBackToUnknown() {
        XCTAssertEqual(MalieMapper.resolveCardType("pokemon"), .pokemon)
        XCTAssertEqual(MalieMapper.resolveCardType("Trainer"), .trainer)
        XCTAssertEqual(MalieMapper.resolveCardType("???"), .unknown)
        XCTAssertEqual(MalieMapper.resolveCardType(nil), .unknown)
    }
}
