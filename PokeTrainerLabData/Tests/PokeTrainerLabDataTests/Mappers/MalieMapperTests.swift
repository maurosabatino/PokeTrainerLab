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
        XCTAssertEqual(italianSets.count, 28)
        let me1 = try XCTUnwrap(italianSets.first)
        XCTAssertEqual(me1.code, "me1")
        XCTAssertEqual(me1.name, "Megaevoluzione")
        XCTAssertEqual(me1.language, italian)
        XCTAssertEqual(me1.seriesID, "me")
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
        let englishPinsir = try XCTUnwrap(englishMapped.first { $0.name == "Ethan's Pinsir" })
        let italianPinsir = try XCTUnwrap(italianMapped.first { $0.identity.deckLimitID == englishPinsir.identity.deckLimitID })
        XCTAssertNotEqual(englishPinsir.id, italianPinsir.id)
        XCTAssertEqual(englishPinsir.identity.functionalCardID, italianPinsir.identity.functionalCardID)
        XCTAssertEqual(italianPinsir.language, italian)
    }

    func test_mapCards_pokemonMapsEveryDomainFieldFromRealFixtures() throws {
        let englishCards = try decoder.decode(
            [MalieCardDTO].self, from: FixtureLoader.data("malie_set_sv10_en")
        )
        let italianCards = try decoder.decode(
            [MalieCardDTO].self, from: FixtureLoader.data("malie_set_sv10_it")
        )

        let mapped = MalieMapper.mapCards(
            englishCards: englishCards,
            localizedCards: italianCards,
            language: italian,
            setCode: "sv10",
            setAbbreviation: "DRI"
        )
        let card = try XCTUnwrap(mapped.first { $0.id == "sv10_1_it-IT" })

        XCTAssertEqual(card.id, "sv10_1_it-IT")
        XCTAssertEqual(card.identity.variantID, "sv10_1_it-IT")
        XCTAssertEqual(card.identity.functionalCardID, "malie_arch_0x9f4a8805")
        XCTAssertEqual(card.identity.deckLimitID, "decklimit_pokemon_ethan's-pinsir")
        XCTAssertEqual(card.identity.localizedNameKey, "malie_loc_pokemon_ethan's-pinsir")
        XCTAssertEqual(card.identity.archetypeID, "0x9f4a8805")
        XCTAssertEqual(card.name, "Pinsir di Armonio")
        XCTAssertEqual(card.cardType, .pokemon)
        XCTAssertEqual(card.language, italian)
        XCTAssertEqual(card.setCode, "sv10")
        XCTAssertEqual(card.setAbbreviation, "DRI")
        XCTAssertEqual(card.setIcon, "DRI_IT")
        XCTAssertEqual(card.regulationMark, "I")
        XCTAssertEqual(card.collectorNumber.full, "001/182")
        XCTAssertEqual(card.collectorNumber.numerator, "001")
        XCTAssertEqual(card.collectorNumber.denominator, "182")
        XCTAssertEqual(card.collectorNumber.numeric, 1)
        XCTAssertEqual(card.rarity?.designation, "UNCOMMON")
        XCTAssertNil(card.foil)
        XCTAssertTrue(card.ruleIdentity.marks.isEmpty)
        XCTAssertEqual(card.sourceMetadata.provider, .malie)
        XCTAssertEqual(card.sourceMetadata.rawTags, ["TRAINERS_POKEMON"])
        XCTAssertNil(card.sourceMetadata.rawSubtype)
        XCTAssertEqual(
            card.images.front?.absoluteString,
            "https://cdn.malie.io/file/malie-io/tcgl/cards/png/it/sv10/sv10_it_001_std.png"
        )
        XCTAssertNil(card.images.foil)
        XCTAssertNil(card.images.etch)

        let details = try XCTUnwrap(card.pokemonDetails)
        XCTAssertEqual(details.stage, "BASIC")
        XCTAssertNil(details.stageText)
        XCTAssertEqual(details.hp, 120)
        XCTAssertEqual(details.types, [.grass])
        XCTAssertEqual(details.weakness?.types, [.fire])
        XCTAssertEqual(details.weakness?.operatorSymbol, "×")
        XCTAssertEqual(details.weakness?.amount, 2)
        XCTAssertEqual(details.retreatCost, 2)
        XCTAssertNil(card.trainerDetails)
        XCTAssertNil(card.energyDetails)

        XCTAssertEqual(card.rules.count, 2)
        guard case let .attack(firstAttack) = card.rules[0] else {
            return XCTFail("Expected first Malie rule to be an attack")
        }
        XCTAssertEqual(firstAttack.name, "Presa")
        XCTAssertNil(firstAttack.text)
        XCTAssertEqual(firstAttack.cost, [.grass])
        XCTAssertEqual(firstAttack.damage?.amount, 20)
        XCTAssertEqual(firstAttack.damage?.rawValue, "20")
        guard case let .attack(secondAttack) = card.rules[1] else {
            return XCTFail("Expected second Malie rule to be an attack")
        }
        XCTAssertEqual(secondAttack.name, "Incitacorno")
        XCTAssertEqual(secondAttack.cost, [.colorless, .colorless, .colorless])
        XCTAssertEqual(secondAttack.damage?.amount, 70)
        XCTAssertEqual(secondAttack.damage?.rawValue, "70+")
    }

    func test_mapCards_foilVariantMapsFoilAndFoilImage() throws {
        let englishCards = try decoder.decode(
            [MalieCardDTO].self, from: FixtureLoader.data("malie_set_sv10_en")
        )
        let mapped = MalieMapper.mapCards(
            englishCards: englishCards,
            localizedCards: englishCards,
            language: english,
            setCode: "sv10",
            setAbbreviation: "DRI"
        )

        let card = try XCTUnwrap(mapped.first { $0.id == "sv10_1_ph_en-US" })
        XCTAssertEqual(card.foil?.type, "FLAT_SILVER")
        XCTAssertEqual(card.foil?.mask, "REVERSE")
        XCTAssertEqual(
            card.images.foil?.absoluteString,
            "https://cdn.malie.io/file/malie-io/tcgl/cards/png/en/sv10/sv10_en_001_ph.foil.png"
        )
    }

    func test_mapCards_trainerMapsSubtypeTextBoxAndReminder() throws {
        let englishCards = try decoder.decode(
            [MalieCardDTO].self, from: FixtureLoader.data("malie_set_sv10_en")
        )
        let mapped = MalieMapper.mapCards(
            englishCards: englishCards,
            localizedCards: englishCards,
            language: english,
            setCode: "sv10",
            setAbbreviation: "DRI"
        )

        let card = try XCTUnwrap(mapped.first { $0.id == "sv10_161_en-US" })
        XCTAssertEqual(card.cardType, .trainer)
        XCTAssertNil(card.pokemonDetails)
        XCTAssertEqual(card.trainerDetails?.subtype, .item)
        XCTAssertEqual(card.trainerDetails?.rawSubtype, "ITEM")
        XCTAssertNil(card.energyDetails)
        XCTAssertEqual(card.sourceMetadata.rawTags, ["ITEM", "TRAINERS_POKEMON"])
        XCTAssertEqual(card.sourceMetadata.rawSubtype, "ITEM")
        XCTAssertEqual(card.rules.count, 2)
        guard case let .textBox(textBox) = card.rules[0] else {
            return XCTFail("Expected trainer text box")
        }
        XCTAssertEqual(textBox.kind, "text_box")
        XCTAssertEqual(
            textBox.text,
            "Heal 30 damage from your Active Pokémon. If that Pokémon is an Arven's Pokémon, heal 100 damage from it instead."
        )
        guard case let .reminder(reminder) = card.rules[1] else {
            return XCTFail("Expected trainer reminder")
        }
        XCTAssertEqual(reminder.kind, "reminder")
        XCTAssertEqual(reminder.text, "You may play any number of Item cards during your turn.")
    }

    func test_mapCards_energyMapsSpecialKindAndTextBox() throws {
        let englishCards = try decoder.decode(
            [MalieCardDTO].self, from: FixtureLoader.data("malie_set_sv10_en")
        )
        let mapped = MalieMapper.mapCards(
            englishCards: englishCards,
            localizedCards: englishCards,
            language: english,
            setCode: "sv10",
            setAbbreviation: "DRI"
        )

        let card = try XCTUnwrap(mapped.first { $0.id == "sv10_182_en-US" })
        XCTAssertEqual(card.cardType, .energy)
        XCTAssertNil(card.pokemonDetails)
        XCTAssertNil(card.trainerDetails)
        XCTAssertEqual(card.energyDetails?.kind, .special)
        guard case let .textBox(textBox) = try XCTUnwrap(card.rules.first) else {
            return XCTFail("Expected energy text box")
        }
        XCTAssertEqual(textBox.kind, "text_box")
        XCTAssertTrue(textBox.text?.contains("provides 2 in any combination") == true)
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
