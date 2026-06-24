import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

final class TCGDexMapperTests: XCTestCase {

    private let decoder = JSONDecoder()
    private let english = CardLanguage.english
    private let italian = CardLanguage(identifier: "it-IT")

    // MARK: - Series

    func test_mapSeries_keepsOrderAndDropsBlankNames() {
        let dtos = [
            TCGDexSeriesDTO(id: "base", name: "Base", logo: nil, numberOfSet: 20),
            TCGDexSeriesDTO(id: "blank", name: "Bianco", logo: nil, numberOfSet: 20),
            TCGDexSeriesDTO(id: "sv", name: "Scarlet & Violet", logo: nil, numberOfSet: 20)
        ]
        let series = TCGDexMapper.mapSeries(dtos: dtos)
        // Entry with nil name still gets its id as fallback name.
        XCTAssertEqual(series.count, 3)
        XCTAssertEqual(series[0].id, "base")
        XCTAssertEqual(series[0].sortOrder, 0)
        XCTAssertEqual(series[2].name, "Scarlet & Violet")
    }

    // MARK: - Sets

    func test_mapSet_buildsCardSetWithLanguageAndCardCount() throws {
        let data = try FixtureLoader.data("tcgdex_sets_en")
        let entries = try decoder.decode([TCGDexSetListEntryDTO].self, from: data)
        guard let base1 = entries.first(where: { $0.id == "base1" }) else {
            return XCTFail("base1 missing from fixture")
        }
        let set = TCGDexMapper.mapSet(base1, language: english, sortOrder: 7)
        XCTAssertEqual(set.code, "base1")
        XCTAssertEqual(set.name, "Base Set")
        XCTAssertEqual(set.language, english)
        XCTAssertEqual(set.recordsCount, 102)
        XCTAssertEqual(set.seriesID, "base")
        XCTAssertEqual(set.sortOrder, 7)
        // Logo URL from list entry must have .webp appended (TCGDex CDN requires it).
        XCTAssertEqual(set.logoURL, "https://assets.tcgdex.net/en/base/base1/logo.webp")
    }

    func test_appendWebPIfNeeded_appendsWhenMissingExtension() {
        XCTAssertEqual(TCGDexMapper.appendWebPIfNeeded("https://assets.tcgdex.net/it/sv/sv10/logo"),
                       "https://assets.tcgdex.net/it/sv/sv10/logo.webp")
        XCTAssertEqual(TCGDexMapper.appendWebPIfNeeded("https://assets.tcgdex.net/univ/sv/sv10/symbol"),
                       "https://assets.tcgdex.net/univ/sv/sv10/symbol.webp")
    }

    func test_appendWebPIfNeeded_doesNotDoubleAppend() {
        XCTAssertEqual(TCGDexMapper.appendWebPIfNeeded("https://example.com/logo.webp"),
                       "https://example.com/logo.webp")
        XCTAssertEqual(TCGDexMapper.appendWebPIfNeeded("https://example.com/logo.png"),
                       "https://example.com/logo.png")
    }

    // MARK: - Cards

    func test_mapCard_englishProducesCanonicalIdentity() throws {
        let englishData = try FixtureLoader.data("tcgdex_card_base1-4_en")
        let englishDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: englishData)

        let card = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: englishDTO,
            localizedDetail: englishDTO,
            language: english,
            fallbackSetCode: "base1",
            fallbackSetAbbreviation: "BS"
        ))

        XCTAssertEqual(card.id, "base1-4_en-US")
        XCTAssertEqual(card.language, english)
        XCTAssertEqual(card.name, "Charizard")
        XCTAssertEqual(card.cardType, .pokemon)
        XCTAssertEqual(card.identity.deckLimitID, "decklimit_pokemon_charizard")
        XCTAssertEqual(card.identity.functionalCardID, "tcgdex_func_charizard")
        XCTAssertNotNil(card.pokemonDetails)
        XCTAssertEqual(card.pokemonDetails?.hp, 120)
    }

    func test_mapCard_italianCarriesSameCanonicalDeckLimit() throws {
        let englishDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_base1-4_en"))
        let italianDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_base1-4_it"))

        let englishCard = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: englishDTO, localizedDetail: englishDTO,
            language: english, fallbackSetCode: "base1", fallbackSetAbbreviation: "BS"
        ))
        let italianCard = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: englishDTO, localizedDetail: italianDTO,
            language: italian, fallbackSetCode: "base1", fallbackSetAbbreviation: "BS"
        ))

        // Different physical printings (different variantID per language) but
        // identical competitive identity — that's the invariant that makes
        // deck validation correct across multi-language collections.
        XCTAssertNotEqual(englishCard.id, italianCard.id)
        XCTAssertEqual(englishCard.identity.deckLimitID, italianCard.identity.deckLimitID)
        XCTAssertEqual(englishCard.identity.functionalCardID, italianCard.identity.functionalCardID)
        XCTAssertEqual(italianCard.name, "Charizard")
    }

    func test_mapCard_italianDetailImageUsesLocalizedPath() throws {
        let englishDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_base1-4_en"))
        // Simulate an Italian card detail whose image URL is language-scoped (/it/…).
        let italianImageJSON = """
        {
          "id": "base1-4",
          "localId": "4",
          "name": "Lizardon",
          "image": "https://assets.tcgdex.net/it/base/base1/4",
          "category": "Pokemon"
        }
        """.data(using: .utf8)!
        let italianDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: italianImageJSON)

        let card = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: englishDTO, localizedDetail: italianDTO,
            language: italian, fallbackSetCode: "base1", fallbackSetAbbreviation: "BS"
        ))
        // Image must come from localizedDetail, not englishDetail.
        XCTAssertEqual(card.images.front?.absoluteString,
                       "https://assets.tcgdex.net/it/base/base1/4/high.webp")
        XCTAssertEqual(card.name, "Lizardon")
    }

    func test_mapCard_localizedDetailFallsBackToEnglishImageWhenAbsent() throws {
        let englishDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_base1-4_en"))
        let localizedNoImageJSON = """
        {"id": "base1-4", "localId": "4", "name": "Lizardon", "category": "Pokemon"}
        """.data(using: .utf8)!
        let localizedDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: localizedNoImageJSON)

        let card = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: englishDTO, localizedDetail: localizedDTO,
            language: italian, fallbackSetCode: "base1", fallbackSetAbbreviation: "BS"
        ))
        // localizedDetail has no image → falls back to englishDetail.image.
        XCTAssertFalse(card.images.front?.absoluteString.contains("/it/") == true)
    }

    func test_mapCard_returnsNilWhenIdMissing() {
        let dto = TCGDexCardDetailDTO(
            id: nil, localId: nil, name: nil, image: nil, category: nil,
            illustrator: nil, rarity: nil, hp: nil, evolveFrom: nil, stage: nil,
            retreat: nil, description: nil, dexId: nil, types: nil,
            regulationMark: nil, suffix: nil, trainerType: nil, energyType: nil,
            abilities: nil, attacks: nil, weaknesses: nil, resistances: nil,
            legal: nil, variants: nil, set: nil
        )
        XCTAssertNil(TCGDexMapper.mapCard(
            englishDetail: dto, localizedDetail: dto,
            language: english, fallbackSetCode: "x", fallbackSetAbbreviation: "X"
        ))
    }

    func test_mapCard_modernSetRegulationMarkIsCanonical() throws {
        let dto = try decoder.decode(
            TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-001_en")
        )
        let card = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: dto, localizedDetail: dto,
            language: english, fallbackSetCode: "sv01", fallbackSetAbbreviation: "SVI"
        ))
        XCTAssertEqual(card.regulationMark, "G")
    }

    func test_resolveCardType_fallsBackToUnknown() {
        XCTAssertEqual(TCGDexMapper.resolveCardType("Mystery"), .unknown)
        XCTAssertEqual(TCGDexMapper.resolveCardType(nil), .unknown)
        XCTAssertEqual(TCGDexMapper.resolveCardType("Pokemon"), .pokemon)
    }

    func test_damageDTO_decodesIntAndString() throws {
        XCTAssertEqual(try decoder.decode(TCGDexDamageDTO.self, from: Data("100".utf8)).rawValue, "100")
        XCTAssertEqual(try decoder.decode(TCGDexDamageDTO.self, from: Data("\"30×\"".utf8)).rawValue, "30×")
        XCTAssertNil(try decoder.decode(TCGDexDamageDTO.self, from: Data("null".utf8)).rawValue)
    }

    func test_deriveSeriesID_stripsTrailingDigits() {
        XCTAssertEqual(TCGDexMapper.deriveSeriesID(fromSetID: "sv10"), "sv")
        XCTAssertEqual(TCGDexMapper.deriveSeriesID(fromSetID: "swsh"), "swsh")
        XCTAssertEqual(TCGDexMapper.deriveSeriesID(fromSetID: "base1"), "base")
    }
}
