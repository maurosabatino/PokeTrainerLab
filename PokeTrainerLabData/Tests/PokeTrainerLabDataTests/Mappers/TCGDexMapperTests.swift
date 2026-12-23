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

    func test_mapSeries_decodesRealPayloadWithoutNumberOfSet() throws {
        let dtos = try decoder.decode([TCGDexSeriesDTO].self, from: FixtureLoader.data("tcgdex_series_en"))
        let sets = try decoder.decode([TCGDexSetListEntryDTO].self, from: FixtureLoader.data("tcgdex_sets_en"))
        let counts = TCGDexMapper.countSetsBySeriesID(sets)

        let series = TCGDexMapper.mapSeries(dtos: dtos, setCountsBySeriesID: counts)

        XCTAssertEqual(series.first?.id, "base")
        XCTAssertEqual(series.first?.numberOfSet, counts["base"])
        XCTAssertTrue(series.contains { $0.id == "sv" })
    }

    func test_countSetsBySeriesID_countsLocalSetsForEachSeries() throws {
        let sets = try decoder.decode([TCGDexSetListEntryDTO].self, from: FixtureLoader.data("tcgdex_sets_en"))

        let counts = TCGDexMapper.countSetsBySeriesID(sets)

        XCTAssertEqual(counts["base"], 5)
        XCTAssertEqual(counts["gym"], 2)
        XCTAssertEqual(counts["sv"], sets.filter { TCGDexMapper.deriveSeriesID(fromSetID: $0.id) == "sv" }.count)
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

    // Regression 2026-12-19 (screenshot Collezione): Italian detail for
    // sv10.5b has no logo, only the universal symbol; mee/30th/me06
    // have no branding fields upstream (30th assets exist PNG-only).
    // Counts must come from cardCount and
    // branding must fall back to derived English/universal candidates.
    func test_mapSetFromDetail_missingLocalizedLogoDerivesEnglishCandidate() throws {
        let json = """
        {"id":"sv10.5b","name":"Luce Nera",
         "symbol":"https://assets.tcgdex.net/univ/sv/sv10.5b/symbol",
         "cardCount":{"official":86,"total":172},
         "serie":{"id":"sv","name":"Scarlatto e Violetto"},"cards":[]}
        """
        let detail = try decoder.decode(TCGDexSetDetailDTO.self, from: Data(json.utf8))
        let set = TCGDexMapper.mapSetFromDetail(detail, language: italian, sortOrder: 0, fallbackID: "sv10.5b")
        XCTAssertEqual(set.recordsCount, 86)
        XCTAssertEqual(set.totalCount, 172)
        XCTAssertEqual(set.expectedCardCount, 172)
        XCTAssertEqual(set.logoURL, "https://assets.tcgdex.net/en/sv/sv10.5b/logo.webp")
        XCTAssertEqual(set.symbolURL, "https://assets.tcgdex.net/univ/sv/sv10.5b/symbol.webp")
        XCTAssertFalse(set.hash.isEmpty)
    }

    func test_mapSetFromDetail_noBrandingUpstreamDerivesCandidatesAndCountsCards() throws {
        let json = """
        {"id":"mee","name":"Megaevoluzione Energia",
         "cardCount":{"official":16,"total":16},
         "serie":{"id":"me","name":"Megaevoluzione"},
         "cards":[{"id":"mee-1"},{"id":"mee-2"}]}
        """
        let detail = try decoder.decode(TCGDexSetDetailDTO.self, from: Data(json.utf8))
        let set = TCGDexMapper.mapSetFromDetail(detail, language: italian, sortOrder: 0, fallbackID: "mee")
        XCTAssertEqual(set.totalCount, 16)
        // Neither logo nor symbol upstream: derived paths are PNG,
        // marking incomplete branding for the candidate chain.
        XCTAssertEqual(set.logoURL, "https://assets.tcgdex.net/en/me/mee/logo.png")
        XCTAssertEqual(set.symbolURL, "https://assets.tcgdex.net/univ/me/mee/symbol.png")
    }

    // Regression 2026-12-19: list fallback must derive the real
    // series segment (`30th` -> `me`, `cel25cc` -> `swsh`) and mark
    // branding-less sets (TG subsets, Dominio Delta `me06`, `30th`)
    // with derived PNG paths so the candidate chain tries PNG and
    // the parent set instead of stopping at a webp 404.
    func test_mapSet_noBrandingUpstreamDerivesSeriesAndPNGMarker() {
        let cases = [
            ("swsh9tg", "swsh"), ("swsh12.5gg", "swsh"), ("cel25cc", "swsh"),
            ("me06", "me"), ("30th", "me"), ("30th-c", "me")
        ]
        for (id, series) in cases {
            let entry = TCGDexSetListEntryDTO(
                id: id, name: id, logo: nil, symbol: nil,
                cardCount: TCGDexCardCountDTO(total: 30, official: 30)
            )
            let set = TCGDexMapper.mapSet(entry, language: italian)
            XCTAssertEqual(set.seriesID, series, id)
            XCTAssertEqual(set.logoURL, "https://assets.tcgdex.net/en/\(series)/\(id)/logo.png", id)
            XCTAssertEqual(
                set.symbolURL, "https://assets.tcgdex.net/univ/\(series)/\(id)/symbol.png", id
            )
            XCTAssertTrue(
                set.brandingURLCandidates.map(\.absoluteString)
                    .contains("https://assets.tcgdex.net/it/\(series)/\(id)/logo.png"),
                "\(id) chain must try the localised PNG logo"
            )
        }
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
        XCTAssertEqual(card.identity.localizedNameKey, "tcgdex_loc_pokemon_charizard")
        XCTAssertNil(card.identity.archetypeID)
        XCTAssertEqual(card.setCode, "base1")
        XCTAssertEqual(card.setAbbreviation, "BS")
        XCTAssertNil(card.setIcon)
        XCTAssertNil(card.regulationMark)
        XCTAssertEqual(card.collectorNumber.full, "4")
        XCTAssertEqual(card.collectorNumber.numerator, "4")
        XCTAssertEqual(card.collectorNumber.denominator, "")
        XCTAssertEqual(card.collectorNumber.numeric, 4)
        XCTAssertEqual(card.rarity?.designation, "Rare")
        XCTAssertEqual(card.foil?.type, "holo")
        XCTAssertTrue(card.ruleIdentity.marks.isEmpty)
        XCTAssertEqual(card.sourceMetadata.provider, .tcgDex)
        XCTAssertTrue(card.sourceMetadata.rawTags.isEmpty)
        XCTAssertNil(card.sourceMetadata.rawSubtype)
        XCTAssertEqual(card.images.front?.absoluteString, "https://assets.tcgdex.net/en/base/base1/4/high.webp")

        let details = try XCTUnwrap(card.pokemonDetails)
        XCTAssertEqual(details.stage, "Stage2")
        XCTAssertNil(details.stageText)
        XCTAssertEqual(details.hp, 120)
        XCTAssertEqual(details.types, [.fire])
        XCTAssertEqual(details.weakness?.types, [.water])
        XCTAssertEqual(details.weakness?.operatorSymbol, "×")
        XCTAssertEqual(details.weakness?.amount, 2)
        XCTAssertEqual(details.retreatCost, 3)
        XCTAssertEqual(details.dexIDs, [6])
        XCTAssertNil(card.trainerDetails)
        XCTAssertNil(card.energyDetails)

        XCTAssertEqual(card.rules.count, 3)
        guard case let .textBox(textBox) = card.rules[0] else {
            return XCTFail("Expected first rule to be a text box")
        }
        XCTAssertEqual(textBox.kind, "flavor")
        XCTAssertNil(textBox.name)
        XCTAssertEqual(details.evolvesFrom, englishDTO.evolveFrom)
        XCTAssertEqual(details.resistances?.count, englishDTO.resistances?.count ?? 0)
        XCTAssertEqual(textBox.text, "Spits fire that is hot enough to melt boulders. Known to unintentionally cause forest fires.")
        guard case let .attack(attack) = card.rules[1] else {
            return XCTFail("Expected second rule to be an attack")
        }
        XCTAssertEqual(attack.name, "Fire Spin")
        XCTAssertEqual(attack.text, "Discard 2 Energy cards attached to Charizard in order to use this attack.")
        XCTAssertEqual(attack.cost, [.fire, .fire, .fire, .fire])
        XCTAssertEqual(attack.damage?.amount, 100)
        XCTAssertEqual(attack.damage?.rawValue, "100")
        guard case let .ability(ability) = card.rules[2] else {
            return XCTFail("Expected third rule to be an ability")
        }
        XCTAssertEqual(ability.name, "Energy Burn")
        let expectedAbilityText = """
        As often as you like during your turn (before your attack), you may turn all Energy attached to Charizard into \
        Fire Energy for the rest of the turn. This power can't be used if Charizard is Asleep, Confused, or Paralyzed.
        """
        XCTAssertEqual(
            ability.text,
            expectedAbilityText
        )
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

    func test_mapCard_localizedPokemonUsesEnglishStructuralEnergyValues() throws {
        let englishDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-001_en"))
        let italianDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-001_it"))

        let card = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: englishDTO,
            localizedDetail: italianDTO,
            language: italian,
            fallbackSetCode: "sv01",
            fallbackSetAbbreviation: "SVI"
        ))

        XCTAssertEqual(card.name, "Pineco")
        XCTAssertEqual(card.rarity?.designation, "Comune")
        XCTAssertEqual(card.images.front?.absoluteString, "https://assets.tcgdex.net/it/sv/sv01/001/high.webp")
        XCTAssertEqual(card.pokemonDetails?.stage, "Basic")
        XCTAssertEqual(card.pokemonDetails?.types, [.grass])
        guard case let .attack(attack) = try XCTUnwrap(card.rules.first) else {
            return XCTFail("Expected a localized attack")
        }
        XCTAssertEqual(attack.name, "Pressadifesa")
        XCTAssertEqual(attack.cost, [.colorless, .colorless])
        XCTAssertEqual(attack.damage?.rawValue, "10")
    }

    func test_mapCard_missingImageDerivesEnglishAssetForPromoSet() throws {
        // Real `mep` payload shape (2026-12-20): no `image` in it/en, while
        // the English CDN asset exists at the canonical me/mep path.
        let json = Data("""
        {"id":"mep-001","localId":"001","name":"Meganium","category":"Pokemon",
         "set":{"id":"mep","name":"MEP Black Star Promos"}}
        """.utf8)
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: json)

        let card = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: dto, localizedDetail: dto,
            language: italian, fallbackSetCode: "mep", fallbackSetAbbreviation: "MEP"
        ))

        XCTAssertEqual(card.images.front?.absoluteString, "https://assets.tcgdex.net/en/me/mep/001/high.webp")
        XCTAssertNil(TCGDexMapper.derivedImageBase(setCode: "sv2a", localId: "170", language: .japanese))
    }

    func test_mapCard_trainerMapsSubtypeAndEffectTextBox() throws {
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-169_en"))

        let card = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: dto,
            localizedDetail: dto,
            language: english,
            fallbackSetCode: "sv01",
            fallbackSetAbbreviation: "SVI"
        ))

        XCTAssertEqual(card.cardType, .trainer)
        XCTAssertNil(card.pokemonDetails)
        XCTAssertEqual(card.trainerDetails?.subtype, .tool)
        XCTAssertEqual(card.trainerDetails?.rawSubtype, "Tool")
        XCTAssertNil(card.energyDetails)
        XCTAssertEqual(card.sourceMetadata.rawSubtype, "Tool")
        guard case let .textBox(textBox) = try XCTUnwrap(card.rules.first) else {
            return XCTFail("Expected trainer effect text box")
        }
        XCTAssertEqual(textBox.kind, "effect")
        let expectedText = """
        If you have more Prize cards remaining than your opponent, the attacks of the Pokémon this card is attached to \
        do 30 more damage to your opponent's Active Pokémon (before applying Weakness and Resistance).
        """
        XCTAssertEqual(
            textBox.text,
            expectedText
        )
    }

    func test_mapCard_energyMapsEnergyKind() throws {
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-257_en"))

        let card = try XCTUnwrap(TCGDexMapper.mapCard(
            englishDetail: dto,
            localizedDetail: dto,
            language: english,
            fallbackSetCode: "sv01",
            fallbackSetAbbreviation: "SVI"
        ))

        XCTAssertEqual(card.cardType, .energy)
        XCTAssertNil(card.pokemonDetails)
        XCTAssertNil(card.trainerDetails)
        XCTAssertEqual(card.energyDetails?.kind, .basic)
        XCTAssertTrue(card.rules.isEmpty)
    }

    func test_mapPricing_mapsCardmarketAndTCGPlayerEntries() throws {
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-001_en"))

        let pricing = try XCTUnwrap(TCGDexMapper.mapPricing(
            englishDetail: dto,
            language: english
        ))

        try assertSV01PinecoPricing(pricing, language: english)
    }

    func test_mapCard_italianDetailImageUsesLocalizedPath() throws {
        let englishDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_base1-4_en"))
        // Simulate an Italian card detail whose image URL is language-scoped (/it/…).
        let italianImageJSON = Data("""
        {
          "id": "base1-4",
          "localId": "4",
          "name": "Lizardon",
          "image": "https://assets.tcgdex.net/it/base/base1/4",
          "category": "Pokemon"
        }
        """.utf8)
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
        let localizedNoImageJSON = Data("""
        {"id": "base1-4", "localId": "4", "name": "Lizardon", "category": "Pokemon"}
        """.utf8)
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
            retreat: nil, description: nil, effect: nil, dexId: nil, types: nil,
            regulationMark: nil, suffix: nil, trainerType: nil, energyType: nil,
            abilities: nil, attacks: nil, weaknesses: nil, resistances: nil,
            legal: nil, variants: nil, variantsDetailed: nil, set: nil, pricing: nil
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

    // Regression 2026-12-19 screenshot: Bulbasaur MEG 001 showed only
    // Regular; TCGDex declares normal + reverse (+ stamped league).
    func test_mapCards_expandsDetailedVariantsKeepingLegacyPrimaryID() throws {
        let json = """
        {"id":"me01-001","localId":"001","name":"Bulbasaur","category":"Pokemon",
         "variants":{"firstEdition":false,"holo":false,"normal":true,"reverse":true,"wPromo":false},
         "variants_detailed":[
          {"type":"normal","size":"standard","variantId":"a"},
          {"type":"reverse","size":"standard","variantId":"b"},
          {"type":"reverse","size":"standard","stamp":["30th-pokeday"],
           "foil":"league","variantId":"c"}],
         "set":{"id":"me01","name":"Mega Evolution"}}
        """
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: Data(json.utf8))
        let cards = TCGDexMapper.mapCards(
            englishDetail: dto, localizedDetail: dto,
            language: italian, fallbackSetCode: "me01", fallbackSetAbbreviation: "MEG"
        )
        XCTAssertEqual(cards.map(\.id), [
            "me01-001_it-IT",
            "me01-001_it-IT__reverse",
            "me01-001_it-IT__reverse+stamp-30th-pokeday+foil-league"
        ])
        XCTAssertNil(cards[0].foil)
        XCTAssertEqual(cards[1].foil?.isReverse, true)
        XCTAssertEqual(Set(cards.map(\.identity.deckLimitID)).count, 1)
    }

    // 30th Celebration: detailed is one `normal` row stamped `30th`,
    // flags say normal+holo. That is ONE real variant (holo + stamp),
    // not plain normal + stamped normal + plain holo phantoms. As the
    // sole variant it keeps the legacy primary ID; ownership recorded
    // on the old `__holo` phantom is merged back in CardDetail.
    func test_mapCards_30thStampedNormalWithHoloFlagIsSingleHoloStampVariant() throws {
        let json = """
        {"id":"30th-001","localId":"001","name":"Bulbasaur","category":"Pokemon",
         "variants":{"firstEdition":false,"holo":true,"normal":true,"reverse":false,"wPromo":false},
         "variants_detailed":[
          {"type":"normal","size":"standard","stamp":["30th"],"variantId":"a"}],
         "set":{"id":"30th","name":"30th Celebration"}}
        """
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: Data(json.utf8))
        let cards = TCGDexMapper.mapCards(
            englishDetail: dto, localizedDetail: dto,
            language: italian, fallbackSetCode: "30th", fallbackSetAbbreviation: "30TH"
        )
        XCTAssertEqual(cards.map(\.id), ["30th-001_it-IT"])
        XCTAssertEqual(cards.first?.foil?.type, "holo+stamp-30th")
    }

    func test_mapCards_publicNinetalesImportsOneStampedPrintingWithoutHoloFlag() throws {
        let json = """
        {"id":"30th-010","localId":"010","name":"Ninetales","category":"Pokemon",
         "image":"https://assets.tcgdex.net/it/me/30th/010",
         "variants":{"firstEdition":false,"holo":false,"normal":true,"reverse":false,"wPromo":false},
         "variants_detailed":[
          {"type":"normal","size":"standard","stamp":["30th-anniversary"],"variantId":"15i9grynjbpddvzw7dk089qr7vfcowuo"}],
         "set":{"id":"30th","name":"30th Celebration"}}
        """
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: Data(json.utf8))
        let cards = TCGDexMapper.mapCards(
            englishDetail: dto, localizedDetail: dto,
            language: italian, fallbackSetCode: "30th", fallbackSetAbbreviation: "30C"
        )
        XCTAssertEqual(cards.map(\.id), ["30th-010_it-IT"])
        XCTAssertEqual(cards.first?.foil?.type, "normal+stamp-30th-anniversary")
    }

    // Same folding when a plain printing also exists: the holo flag
    // upgrades only the stamped row, booleans add no phantom rows.
    func test_mapCards_holoFlagUpgradesOnlyStampedRowBesidePlainNormal() throws {
        let json = """
        {"id":"30th-002","localId":"002","name":"Ivysaur","category":"Pokemon",
         "variants":{"holo":true,"normal":true,"reverse":true},
         "variants_detailed":[
          {"type":"normal","size":"standard","variantId":"a"},
          {"type":"normal","size":"standard","stamp":["30th"],"variantId":"b"}],
         "set":{"id":"30th","name":"30th Celebration"}}
        """
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: Data(json.utf8))
        let cards = TCGDexMapper.mapCards(
            englishDetail: dto, localizedDetail: dto,
            language: italian, fallbackSetCode: "30th", fallbackSetAbbreviation: "30TH"
        )
        XCTAssertEqual(cards.map(\.id), [
            "30th-002_it-IT",
            "30th-002_it-IT__holo+stamp-30th"
        ])
        XCTAssertNil(cards[0].foil)
        XCTAssertEqual(cards[1].foil?.type, "holo+stamp-30th")
    }

    // A foil pattern in detailed suppresses boolean synthesis too:
    // normal/reverse flags describe the detailed row, not extra rows.
    func test_mapCards_detailedFoilSuppressesBooleanPhantoms() throws {
        let json = """
        {"id":"me01-010","localId":"010","name":"Pikachu","category":"Pokemon",
         "variants":{"holo":true,"normal":true,"reverse":true},
         "variants_detailed":[
          {"type":"normal","size":"standard","foil":"cosmos","variantId":"a"}],
         "set":{"id":"me01","name":"Mega Evolution"}}
        """
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: Data(json.utf8))
        let cards = TCGDexMapper.mapCards(
            englishDetail: dto, localizedDetail: dto,
            language: english, fallbackSetCode: "me01", fallbackSetAbbreviation: "MEG"
        )
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards.first?.foil?.type, "holo+foil-cosmos")
    }

    func test_mapCards_booleanReverseWithoutDetailedStillExpands() throws {
        let json = """
        {"id":"sv01-001","localId":"001","name":"Sprigatito","category":"Pokemon",
         "variants":{"normal":true,"reverse":true},
         "set":{"id":"sv01","name":"Scarlet & Violet"}}
        """
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: Data(json.utf8))
        let cards = TCGDexMapper.mapCards(
            englishDetail: dto, localizedDetail: dto,
            language: english, fallbackSetCode: "sv01", fallbackSetAbbreviation: "SVI"
        )
        XCTAssertEqual(cards.count, 2)
        XCTAssertEqual(cards.last?.foil?.isReverse, true)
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
        XCTAssertEqual(TCGDexMapper.deriveSeriesID(fromSetID: "cel25"), "swsh")
        XCTAssertEqual(TCGDexMapper.deriveSeriesID(fromSetID: "cel25cc"), "swsh")
        XCTAssertEqual(TCGDexMapper.deriveSeriesID(fromSetID: "30th"), "me")
        XCTAssertEqual(TCGDexMapper.deriveSeriesID(fromSetID: "30th-c"), "me")
        XCTAssertEqual(TCGDexMapper.deriveSeriesID(fromSetID: "mee"), "me")
        XCTAssertEqual(TCGDexMapper.deriveSeriesID(fromSetID: "me06"), "me")
        XCTAssertEqual(TCGDexMapper.deriveSeriesID(fromSetID: "swsh9tg"), "swsh")
    }
}

private func assertSV01PinecoPricing(
    _ pricing: CardPricing,
    language: CardLanguage,
    file: StaticString = #filePath,
    line: UInt = #line
) throws {
    XCTAssertEqual(pricing.variantID, "sv01-001_en-US", file: file, line: line)
    XCTAssertEqual(pricing.language, language, file: file, line: line)
    XCTAssertEqual(pricing.sourceProvider, .tcgDex, file: file, line: line)
    XCTAssertEqual(pricing.refreshedAt, "2026-06-27T21:03:49.996Z", file: file, line: line)
    let cardmarket = try XCTUnwrap(
        pricing.entries.first { $0.market == .cardmarket && $0.variant == nil },
        file: file,
        line: line
    )
    XCTAssertEqual(cardmarket.currencyCode, "EUR", file: file, line: line)
    XCTAssertEqual(cardmarket.productID, "702298", file: file, line: line)
    XCTAssertEqual(cardmarket.low, 0.02, file: file, line: line)
    XCTAssertEqual(cardmarket.average, 3.68, file: file, line: line)
    XCTAssertEqual(cardmarket.trend, 7.44, file: file, line: line)
    let normal = try XCTUnwrap(
        pricing.entries.first { $0.market == .tcgPlayer && $0.variant == "normal" },
        file: file,
        line: line
    )
    XCTAssertEqual(normal.currencyCode, "USD", file: file, line: line)
    XCTAssertEqual(normal.productID, "487828", file: file, line: line)
    XCTAssertEqual(normal.low, 0.01, file: file, line: line)
    XCTAssertEqual(normal.mid, 0.15, file: file, line: line)
    XCTAssertEqual(normal.high, 19.98, file: file, line: line)
    XCTAssertEqual(normal.marketPrice, 0.08, file: file, line: line)
    let reverse = try XCTUnwrap(
        pricing.entries.first { $0.market == .tcgPlayer && $0.variant == "reverse-holofoil" },
        file: file,
        line: line
    )
    XCTAssertEqual(reverse.marketPrice, 0.16, file: file, line: line)
}
