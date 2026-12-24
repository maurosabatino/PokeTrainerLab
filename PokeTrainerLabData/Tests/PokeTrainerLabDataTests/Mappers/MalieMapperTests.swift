import Foundation
import Testing
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

@Suite(.serialized)
final class MalieMapperTests {
    private let decoder = JSONDecoder()
    private let english = CardLanguage.english
    private let italian = CardLanguage(identifier: "it-IT")

    @Test
    func test_mapSets_filtersByLanguage() throws {
        let data = try FixtureLoader.data("malie_index")
        let index = try decoder.decode(MalieSetIndexDTO.self, from: data)
        let italianSets = MalieMapper.mapSets(from: index, language: italian)
        #expect((italianSets.count) == 28)
        let me1 = try #require(italianSets.first)
        #expect((me1.code) == "me1")
        #expect((me1.name) == "Megaevoluzione")
        #expect((me1.language) == italian)
        #expect((me1.seriesID) == "me")
    }

    @Test
    func test_mapSeries_isInferredFromSetCodes() throws {
        let index = try decoder.decode(
            MalieSetIndexDTO.self, from: FixtureLoader.data("malie_index")
        )
        let series = MalieMapper.mapSeries(from: index)
        #expect(series.contains { $0.id == "sv" })
    }

    @Test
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
        #expect((englishMapped.count) == (italianMapped.count))
        let englishPinsir = try #require(englishMapped.first { $0.name == "Ethan's Pinsir" })
        let italianPinsir = try #require(italianMapped.first { $0.identity.deckLimitID == englishPinsir.identity.deckLimitID })
        #expect((englishPinsir.id) != (italianPinsir.id))
        #expect((englishPinsir.identity.functionalCardID) == (italianPinsir.identity.functionalCardID))
        #expect((italianPinsir.language) == italian)
    }

    @Test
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
        let card = try #require(mapped.first { $0.id == "sv10_1_it-IT" })

        #expect((card.id) == "sv10_1_it-IT")
        #expect((card.identity.variantID) == "sv10_1_it-IT")
        #expect((card.identity.functionalCardID) == "malie_arch_0x9f4a8805")
        #expect((card.identity.deckLimitID) == "decklimit_pokemon_ethan's-pinsir")
        #expect((card.identity.localizedNameKey) == "malie_loc_pokemon_ethan's-pinsir")
        #expect((card.identity.archetypeID) == "0x9f4a8805")
        #expect((card.name) == "Pinsir di Armonio")
        #expect((card.cardType) == .pokemon)
        #expect((card.language) == italian)
        #expect((card.setCode) == "sv10")
        #expect((card.setAbbreviation) == "DRI")
        #expect((card.setIcon) == "DRI_IT")
        #expect((card.regulationMark) == "I")
        #expect((card.collectorNumber.full) == "001/182")
        #expect((card.collectorNumber.numerator) == "001")
        #expect((card.collectorNumber.denominator) == "182")
        #expect((card.collectorNumber.numeric) == 1)
        #expect((card.rarity?.designation) == "UNCOMMON")
        #expect((card.foil) == nil)
        #expect(card.ruleIdentity.marks.isEmpty)
        #expect((card.sourceMetadata.provider) == .malie)
        #expect((card.sourceMetadata.rawTags) == ["TRAINERS_POKEMON"])
        #expect((card.sourceMetadata.rawSubtype) == nil)
        #expect((card.images.front?.absoluteString) == "https://cdn.malie.io/file/malie-io/tcgl/cards/png/it/sv10/sv10_it_001_std.png")
        #expect((card.images.foil) == nil)
        #expect((card.images.etch) == nil)

        let details = try #require(card.pokemonDetails)
        #expect((details.stage) == "BASIC")
        #expect((details.stageText) == nil)
        #expect((details.hp) == 120)
        #expect((details.types) == [.grass])
        #expect((details.weakness?.types) == [.fire])
        #expect((details.weakness?.operatorSymbol) == "×")
        #expect((details.weakness?.amount) == 2)
        #expect((details.retreatCost) == 2)
        #expect((card.trainerDetails) == nil)
        #expect((card.energyDetails) == nil)

        #expect((card.rules.count) == 2)
        guard case let .attack(firstAttack) = card.rules[0] else {
            Issue.record(Comment(rawValue: "Expected first Malie rule to be an attack"))
            return
        }
        #expect((firstAttack.name) == "Presa")
        #expect((firstAttack.text) == nil)
        #expect((firstAttack.cost) == [.grass])
        #expect((firstAttack.damage?.amount) == 20)
        #expect((firstAttack.damage?.rawValue) == "20")
        guard case let .attack(secondAttack) = card.rules[1] else {
            Issue.record(Comment(rawValue: "Expected second Malie rule to be an attack"))
            return
        }
        #expect((secondAttack.name) == "Incitacorno")
        #expect((secondAttack.cost) == [.colorless, .colorless, .colorless])
        #expect((secondAttack.damage?.amount) == 70)
        #expect((secondAttack.damage?.rawValue) == "70+")
    }

    @Test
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

        let card = try #require(mapped.first { $0.id == "sv10_1_ph_en-US" })
        #expect((card.foil?.type) == "FLAT_SILVER")
        #expect((card.foil?.mask) == "REVERSE")
        #expect((card.images.foil?.absoluteString) == "https://cdn.malie.io/file/malie-io/tcgl/cards/png/en/sv10/sv10_en_001_ph.foil.png")
    }

    @Test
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

        let card = try #require(mapped.first { $0.id == "sv10_161_en-US" })
        #expect((card.cardType) == .trainer)
        #expect((card.pokemonDetails) == nil)
        #expect((card.trainerDetails?.subtype) == .item)
        #expect((card.trainerDetails?.rawSubtype) == "ITEM")
        #expect((card.energyDetails) == nil)
        #expect((card.sourceMetadata.rawTags) == ["ITEM", "TRAINERS_POKEMON"])
        #expect((card.sourceMetadata.rawSubtype) == "ITEM")
        #expect((card.rules.count) == 2)
        guard case let .textBox(textBox) = card.rules[0] else {
            Issue.record(Comment(rawValue: "Expected trainer text box"))
            return
        }
        #expect((textBox.kind) == "text_box")
        #expect((textBox.text) == "Heal 30 damage from your Active Pokémon. If that Pokémon is an Arven's Pokémon, heal 100 damage from it instead.")
        guard case let .reminder(reminder) = card.rules[1] else {
            Issue.record(Comment(rawValue: "Expected trainer reminder"))
            return
        }
        #expect((reminder.kind) == "reminder")
        #expect((reminder.text) == "You may play any number of Item cards during your turn.")
    }

    @Test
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

        let card = try #require(mapped.first { $0.id == "sv10_182_en-US" })
        #expect((card.cardType) == .energy)
        #expect((card.pokemonDetails) == nil)
        #expect((card.trainerDetails) == nil)
        #expect((card.energyDetails?.kind) == .special)
        guard case let .textBox(textBox) = try #require(card.rules.first) else {
            Issue.record(Comment(rawValue: "Expected energy text box"))
            return
        }
        #expect((textBox.kind) == "text_box")
        #expect(textBox.text?.contains("provides 2 in any combination") == true)
    }

    @Test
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
        #expect(mapped.isEmpty)
    }

    @Test
    func test_normalizeLanguage_collapsesRegionTags() {
        #expect((MalieMapper.normalizeLanguage("en-US")) == "en-US")
        #expect((MalieMapper.normalizeLanguage("IT-IT")) == "it-IT")
        #expect((MalieMapper.normalizeLanguage("pt-BR")) == "pt-BR")
        #expect((MalieMapper.normalizeLanguage("xx")) == "xx")
    }

    @Test
    func test_extractSetCode_handlesVersionedPath() {
        #expect((MalieMapper.extractSetCode(fromPath: "v0.1.9.12/sv10.it-IT.json")) == "sv10")
        #expect((MalieMapper.extractSetCode(fromPath: "v1/swsh1.en-US.json")) == "swsh1")
        #expect((MalieMapper.extractSetCode(fromPath: "noslashes.json")) == "noslashes")
    }

    @Test
    func test_resolveCardType_fallsBackToUnknown() {
        #expect((MalieMapper.resolveCardType("pokemon")) == .pokemon)
        #expect((MalieMapper.resolveCardType("Trainer")) == .trainer)
        #expect((MalieMapper.resolveCardType("???")) == .unknown)
        #expect((MalieMapper.resolveCardType(nil)) == .unknown)
    }
}
