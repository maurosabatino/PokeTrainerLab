import Foundation
import Testing
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

@Suite(.serialized)
final class TCGDexMapperTests {
    private let decoder = JSONDecoder()
    private let english = CardLanguage.english
    private let italian = CardLanguage(identifier: "it-IT")

    // MARK: - Series

    @Test
    func test_mapSeries_keepsOrderAndDropsBlankNames() {
        let dtos = [
            TCGDexSeriesDTO(id: "base", name: "Base", logo: nil, numberOfSet: 20),
            TCGDexSeriesDTO(id: "blank", name: "Bianco", logo: nil, numberOfSet: 20),
            TCGDexSeriesDTO(id: "sv", name: "Scarlet & Violet", logo: nil, numberOfSet: 20)
        ]
        let series = TCGDexMapper.mapSeries(dtos: dtos)
        // Entry with nil name still gets its id as fallback name.
        #expect((series.count) == 3)
        #expect((series[0].id) == "base")
        #expect((series[0].sortOrder) == 0)
        #expect((series[2].name) == "Scarlet & Violet")
    }

    @Test
    func test_mapSeries_decodesRealPayloadWithoutNumberOfSet() throws {
        let dtos = try decoder.decode([TCGDexSeriesDTO].self, from: FixtureLoader.data("tcgdex_series_en"))
        let sets = try decoder.decode([TCGDexSetListEntryDTO].self, from: FixtureLoader.data("tcgdex_sets_en"))
        let counts = TCGDexMapper.countSetsBySeriesID(sets)

        let series = TCGDexMapper.mapSeries(dtos: dtos, setCountsBySeriesID: counts)

        #expect((series.first?.id) == "base")
        #expect((series.first?.numberOfSet) == counts["base"])
        #expect(series.contains { $0.id == "sv" })
    }

    @Test
    func test_countSetsBySeriesID_countsLocalSetsForEachSeries() throws {
        let sets = try decoder.decode([TCGDexSetListEntryDTO].self, from: FixtureLoader.data("tcgdex_sets_en"))

        let counts = TCGDexMapper.countSetsBySeriesID(sets)

        #expect(counts["base"] == 5)
        #expect(counts["gym"] == 2)
        #expect(counts["sv"] == (sets.filter { TCGDexMapper.deriveSeriesID(fromSetID: $0.id) == "sv" }.count))
    }

    // MARK: - Sets

    @Test
    func test_mapSet_buildsCardSetWithLanguageAndCardCount() throws {
        let data = try FixtureLoader.data("tcgdex_sets_en")
        let entries = try decoder.decode([TCGDexSetListEntryDTO].self, from: data)
        guard let base1 = entries.first(where: { $0.id == "base1" }) else {
            Issue.record(Comment(rawValue: "base1 missing from fixture"))
            return
        }
        let set = TCGDexMapper.mapSet(base1, language: english, sortOrder: 7)
        #expect((set.code) == "base1")
        #expect((set.name) == "Base Set")
        #expect((set.language) == english)
        #expect((set.recordsCount) == 102)
        #expect((set.seriesID) == "base")
        #expect((set.sortOrder) == 7)
        // Logo URL from list entry must have .webp appended (TCGDex CDN requires it).
        #expect((set.logoURL) == "https://assets.tcgdex.net/en/base/base1/logo.webp")
    }

    // Regression 2026-12-19 (screenshot Collezione): Italian detail for
    // sv10.5b has no logo, only the universal symbol; mee/30th/me06
    // have no branding fields upstream (30th assets exist PNG-only).
    // Counts must come from cardCount and
    // branding must fall back to derived English/universal candidates.
    @Test
    func test_mapSetFromDetail_missingLocalizedLogoDerivesEnglishCandidate() throws {
        let json = """
        {"id":"sv10.5b","name":"Luce Nera",
         "symbol":"https://assets.tcgdex.net/univ/sv/sv10.5b/symbol",
         "cardCount":{"official":86,"total":172},
         "serie":{"id":"sv","name":"Scarlatto e Violetto"},"cards":[]}
        """
        let detail = try decoder.decode(TCGDexSetDetailDTO.self, from: Data(json.utf8))
        let set = TCGDexMapper.mapSetFromDetail(detail, language: italian, sortOrder: 0, fallbackID: "sv10.5b")
        #expect((set.recordsCount) == 86)
        #expect((set.totalCount) == 172)
        #expect((set.expectedCardCount) == 172)
        #expect((set.logoURL) == "https://assets.tcgdex.net/en/sv/sv10.5b/logo.webp")
        #expect((set.symbolURL) == "https://assets.tcgdex.net/univ/sv/sv10.5b/symbol.webp")
        #expect(!(set.hash.isEmpty))
    }

    @Test
    func test_mapSetFromDetail_noBrandingUpstreamDerivesCandidatesAndCountsCards() throws {
        let json = """
        {"id":"mee","name":"Megaevoluzione Energia",
         "cardCount":{"official":16,"total":16},
         "serie":{"id":"me","name":"Megaevoluzione"},
         "cards":[{"id":"mee-1"},{"id":"mee-2"}]}
        """
        let detail = try decoder.decode(TCGDexSetDetailDTO.self, from: Data(json.utf8))
        let set = TCGDexMapper.mapSetFromDetail(detail, language: italian, sortOrder: 0, fallbackID: "mee")
        #expect((set.totalCount) == 16)
        // Neither logo nor symbol upstream: derived paths are PNG,
        // marking incomplete branding for the candidate chain.
        #expect((set.logoURL) == "https://assets.tcgdex.net/en/me/mee/logo.png")
        #expect((set.symbolURL) == "https://assets.tcgdex.net/univ/me/mee/symbol.png")
    }

    // Regression 2026-12-19: list fallback must derive the real
    // series segment (`30th` -> `me`, `cel25cc` -> `swsh`) and mark
    // branding-less sets (TG subsets, Dominio Delta `me06`, `30th`)
    // with derived PNG paths so the candidate chain tries PNG and
    // the parent set instead of stopping at a webp 404.
    @Test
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
            #expect((set.seriesID) == series, Comment(rawValue: id))
            #expect((set.logoURL) == "https://assets.tcgdex.net/en/\(series)/\(id)/logo.png", Comment(rawValue: id))
            #expect((set.symbolURL) == "https://assets.tcgdex.net/univ/\(series)/\(id)/symbol.png", Comment(rawValue: id))
            #expect(set.brandingURLCandidates.map(\.absoluteString)
                .contains("https://assets.tcgdex.net/it/\(series)/\(id)/logo.png"), Comment(rawValue: "\(id) chain must try the localised PNG logo"))
        }
    }

    @Test
    func test_appendWebPIfNeeded_appendsWhenMissingExtension() {
        #expect((TCGDexMapper.appendWebPIfNeeded("https://assets.tcgdex.net/it/sv/sv10/logo")) == "https://assets.tcgdex.net/it/sv/sv10/logo.webp")
        #expect((TCGDexMapper.appendWebPIfNeeded("https://assets.tcgdex.net/univ/sv/sv10/symbol")) == "https://assets.tcgdex.net/univ/sv/sv10/symbol.webp")
    }

    @Test
    func test_appendWebPIfNeeded_doesNotDoubleAppend() {
        #expect((TCGDexMapper.appendWebPIfNeeded("https://example.com/logo.webp")) == "https://example.com/logo.webp")
        #expect((TCGDexMapper.appendWebPIfNeeded("https://example.com/logo.png")) == "https://example.com/logo.png")
    }

    // MARK: - Cards

    @Test
    func test_mapCard_englishProducesCanonicalIdentity() throws {
        let englishData = try FixtureLoader.data("tcgdex_card_base1-4_en")
        let englishDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: englishData)

        let card = try #require(TCGDexMapper.mapCard(
            englishDetail: englishDTO,
            localizedDetail: englishDTO,
            language: english,
            fallbackSetCode: "base1",
            fallbackSetAbbreviation: "BS"
        ))

        #expect((card.id) == "base1-4_en-US")
        #expect((card.language) == english)
        #expect((card.name) == "Charizard")
        #expect((card.cardType) == .pokemon)
        #expect((card.identity.deckLimitID) == "decklimit_pokemon_charizard")
        #expect((card.identity.functionalCardID) == "tcgdex_func_charizard")
        #expect((card.identity.localizedNameKey) == "tcgdex_loc_pokemon_charizard")
        #expect((card.identity.archetypeID) == nil)
        #expect((card.setCode) == "base1")
        #expect((card.setAbbreviation) == "BS")
        #expect((card.setIcon) == nil)
        #expect((card.regulationMark) == nil)
        #expect((card.collectorNumber.full) == "4")
        #expect((card.collectorNumber.numerator) == "4")
        #expect((card.collectorNumber.denominator) == "")
        #expect((card.collectorNumber.numeric) == 4)
        #expect((card.rarity?.designation) == "Rare")
        #expect((card.foil?.type) == "holo")
        #expect(card.ruleIdentity.marks.isEmpty)
        #expect((card.sourceMetadata.provider) == .tcgDex)
        #expect(card.sourceMetadata.rawTags.isEmpty)
        #expect((card.sourceMetadata.rawSubtype) == nil)
        #expect((card.images.front?.absoluteString) == "https://assets.tcgdex.net/en/base/base1/4/high.webp")

        let details = try #require(card.pokemonDetails)
        #expect((details.stage) == "Stage2")
        #expect((details.stageText) == nil)
        #expect((details.hp) == 120)
        #expect((details.types) == [.fire])
        #expect((details.weakness?.types) == [.water])
        #expect((details.weakness?.operatorSymbol) == "×")
        #expect((details.weakness?.amount) == 2)
        #expect((details.retreatCost) == 3)
        #expect((details.dexIDs) == [6])
        #expect((card.trainerDetails) == nil)
        #expect((card.energyDetails) == nil)

        #expect((card.rules.count) == 3)
        guard case let .textBox(textBox) = card.rules[0] else {
            Issue.record(Comment(rawValue: "Expected first rule to be a text box"))
            return
        }
        #expect((textBox.kind) == "flavor")
        #expect((textBox.name) == nil)
        #expect((details.evolvesFrom) == (englishDTO.evolveFrom))
        #expect((details.resistances?.count) == (englishDTO.resistances?.count ?? 0))
        #expect((textBox.text) == "Spits fire that is hot enough to melt boulders. Known to unintentionally cause forest fires.")
        guard case let .attack(attack) = card.rules[1] else {
            Issue.record(Comment(rawValue: "Expected second rule to be an attack"))
            return
        }
        #expect((attack.name) == "Fire Spin")
        #expect((attack.text) == "Discard 2 Energy cards attached to Charizard in order to use this attack.")
        #expect((attack.cost) == [.fire, .fire, .fire, .fire])
        #expect((attack.damage?.amount) == 100)
        #expect((attack.damage?.rawValue) == "100")
        guard case let .ability(ability) = card.rules[2] else {
            Issue.record(Comment(rawValue: "Expected third rule to be an ability"))
            return
        }
        #expect((ability.name) == "Energy Burn")
        let expectedAbilityText = """
        As often as you like during your turn (before your attack), you may turn all Energy attached to Charizard into \
        Fire Energy for the rest of the turn. This power can't be used if Charizard is Asleep, Confused, or Paralyzed.
        """
        #expect((ability.text) == expectedAbilityText)
    }

    @Test
    func test_mapCard_italianCarriesSameCanonicalDeckLimit() throws {
        let englishDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_base1-4_en"))
        let italianDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_base1-4_it"))

        let englishCard = try #require(TCGDexMapper.mapCard(
            englishDetail: englishDTO, localizedDetail: englishDTO,
            language: english, fallbackSetCode: "base1", fallbackSetAbbreviation: "BS"
        ))
        let italianCard = try #require(TCGDexMapper.mapCard(
            englishDetail: englishDTO, localizedDetail: italianDTO,
            language: italian, fallbackSetCode: "base1", fallbackSetAbbreviation: "BS"
        ))

        // Different physical printings (different variantID per language) but
        // identical competitive identity — that's the invariant that makes
        // deck validation correct across multi-language collections.
        #expect((englishCard.id) != (italianCard.id))
        #expect((englishCard.identity.deckLimitID) == (italianCard.identity.deckLimitID))
        #expect((englishCard.identity.functionalCardID) == (italianCard.identity.functionalCardID))
        #expect((italianCard.name) == "Charizard")
    }

    @Test
    func test_mapCard_localizedPokemonUsesEnglishStructuralEnergyValues() throws {
        let englishDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-001_en"))
        let italianDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-001_it"))

        let card = try #require(TCGDexMapper.mapCard(
            englishDetail: englishDTO,
            localizedDetail: italianDTO,
            language: italian,
            fallbackSetCode: "sv01",
            fallbackSetAbbreviation: "SVI"
        ))

        #expect((card.name) == "Pineco")
        #expect((card.rarity?.designation) == "Comune")
        #expect((card.images.front?.absoluteString) == "https://assets.tcgdex.net/it/sv/sv01/001/high.webp")
        #expect((card.pokemonDetails?.stage) == "Basic")
        #expect((card.pokemonDetails?.types) == [.grass])
        guard case let .attack(attack) = try #require(card.rules.first) else {
            Issue.record(Comment(rawValue: "Expected a localized attack"))
            return
        }
        #expect((attack.name) == "Pressadifesa")
        #expect((attack.cost) == [.colorless, .colorless])
        #expect((attack.damage?.rawValue) == "10")
    }

    @Test
    func test_mapCard_missingImageDerivesEnglishAssetForPromoSet() throws {
        // Real `mep` payload shape (2026-12-20): no `image` in it/en, while
        // the English CDN asset exists at the canonical me/mep path.
        let json = Data("""
        {"id":"mep-001","localId":"001","name":"Meganium","category":"Pokemon",
         "set":{"id":"mep","name":"MEP Black Star Promos"}}
        """.utf8)
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: json)

        let card = try #require(TCGDexMapper.mapCard(
            englishDetail: dto, localizedDetail: dto,
            language: italian, fallbackSetCode: "mep", fallbackSetAbbreviation: "MEP"
        ))

        #expect((card.images.front?.absoluteString) == "https://assets.tcgdex.net/en/me/mep/001/high.webp")
        #expect((TCGDexMapper.derivedImageBase(setCode: "sv2a", localId: "170", language: .japanese)) == nil)
    }

    @Test
    func test_mapCard_trainerMapsSubtypeAndEffectTextBox() throws {
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-169_en"))

        let card = try #require(TCGDexMapper.mapCard(
            englishDetail: dto,
            localizedDetail: dto,
            language: english,
            fallbackSetCode: "sv01",
            fallbackSetAbbreviation: "SVI"
        ))

        #expect((card.cardType) == .trainer)
        #expect((card.pokemonDetails) == nil)
        #expect((card.trainerDetails?.subtype) == .tool)
        #expect((card.trainerDetails?.rawSubtype) == "Tool")
        #expect((card.energyDetails) == nil)
        #expect((card.sourceMetadata.rawSubtype) == "Tool")
        guard case let .textBox(textBox) = try #require(card.rules.first) else {
            Issue.record(Comment(rawValue: "Expected trainer effect text box"))
            return
        }
        #expect((textBox.kind) == "effect")
        let expectedText = """
        If you have more Prize cards remaining than your opponent, the attacks of the Pokémon this card is attached to \
        do 30 more damage to your opponent's Active Pokémon (before applying Weakness and Resistance).
        """
        #expect((textBox.text) == expectedText)
    }

    @Test
    func test_mapCard_energyMapsEnergyKind() throws {
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-257_en"))

        let card = try #require(TCGDexMapper.mapCard(
            englishDetail: dto,
            localizedDetail: dto,
            language: english,
            fallbackSetCode: "sv01",
            fallbackSetAbbreviation: "SVI"
        ))

        #expect((card.cardType) == .energy)
        #expect((card.pokemonDetails) == nil)
        #expect((card.trainerDetails) == nil)
        #expect((card.energyDetails?.kind) == .basic)
        #expect(card.rules.isEmpty)
    }

    @Test
    func test_mapPricing_mapsCardmarketAndTCGPlayerEntries() throws {
        let dto = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-001_en"))

        let pricing = try #require(TCGDexMapper.mapPricing(
            englishDetail: dto,
            language: english
        ))

        try assertSV01PinecoPricing(pricing, language: english)
    }

    @Test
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

        let card = try #require(TCGDexMapper.mapCard(
            englishDetail: englishDTO, localizedDetail: italianDTO,
            language: italian, fallbackSetCode: "base1", fallbackSetAbbreviation: "BS"
        ))
        // Image must come from localizedDetail, not englishDetail.
        #expect((card.images.front?.absoluteString) == "https://assets.tcgdex.net/it/base/base1/4/high.webp")
        #expect((card.name) == "Lizardon")
    }

    @Test
    func test_mapCard_localizedDetailFallsBackToEnglishImageWhenAbsent() throws {
        let englishDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_base1-4_en"))
        let localizedNoImageJSON = Data("""
        {"id": "base1-4", "localId": "4", "name": "Lizardon", "category": "Pokemon"}
        """.utf8)
        let localizedDTO = try decoder.decode(TCGDexCardDetailDTO.self, from: localizedNoImageJSON)

        let card = try #require(TCGDexMapper.mapCard(
            englishDetail: englishDTO, localizedDetail: localizedDTO,
            language: italian, fallbackSetCode: "base1", fallbackSetAbbreviation: "BS"
        ))
        // localizedDetail has no image → falls back to englishDetail.image.
        #expect(!(card.images.front?.absoluteString.contains("/it/") == true))
    }

    @Test
    func test_mapCard_returnsNilWhenIdMissing() {
        let dto = TCGDexCardDetailDTO(
            id: nil, localId: nil, name: nil, image: nil, category: nil,
            illustrator: nil, rarity: nil, hp: nil, evolveFrom: nil, stage: nil,
            retreat: nil, description: nil, effect: nil, dexId: nil, types: nil,
            regulationMark: nil, suffix: nil, trainerType: nil, energyType: nil,
            abilities: nil, attacks: nil, weaknesses: nil, resistances: nil,
            legal: nil, variants: nil, variantsDetailed: nil, set: nil, pricing: nil
        )
        #expect((TCGDexMapper.mapCard(
            englishDetail: dto, localizedDetail: dto,
            language: english, fallbackSetCode: "x", fallbackSetAbbreviation: "X"
        )) == nil)
    }

    @Test
    func test_mapCard_modernSetRegulationMarkIsCanonical() throws {
        let dto = try decoder.decode(
            TCGDexCardDetailDTO.self, from: FixtureLoader.data("tcgdex_card_sv01-001_en")
        )
        let card = try #require(TCGDexMapper.mapCard(
            englishDetail: dto, localizedDetail: dto,
            language: english, fallbackSetCode: "sv01", fallbackSetAbbreviation: "SVI"
        ))
        #expect((card.regulationMark) == "G")
    }

    // Regression 2026-12-19 screenshot: Bulbasaur MEG 001 showed only
    // Regular; TCGDex declares normal + reverse (+ stamped league).
    @Test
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
        #expect((cards.map(\.id)) == [
            "me01-001_it-IT",
            "me01-001_it-IT__reverse",
            "me01-001_it-IT__reverse+stamp-30th-pokeday+foil-league"
        ])
        #expect((cards[0].foil) == nil)
        #expect((cards[1].foil?.isReverse) == true)
        #expect((Set(cards.map(\.identity.deckLimitID)).count) == 1)
    }

    // 30th Celebration: detailed is one `normal` row stamped `30th`,
    // flags say normal+holo. That is ONE real variant (holo + stamp),
    // not plain normal + stamped normal + plain holo phantoms. As the
    // sole variant it keeps the legacy primary ID; ownership recorded
    // on the old `__holo` phantom is merged back in CardDetail.
    @Test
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
        #expect((cards.map(\.id)) == ["30th-001_it-IT"])
        #expect((cards.first?.foil?.type) == "holo+stamp-30th")
    }

    @Test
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
        #expect((cards.map(\.id)) == ["30th-010_it-IT"])
        #expect((cards.first?.foil?.type) == "normal+stamp-30th-anniversary")
    }

    // Same folding when a plain printing also exists: the holo flag
    // upgrades only the stamped row, booleans add no phantom rows.
    @Test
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
        #expect((cards.map(\.id)) == [
            "30th-002_it-IT",
            "30th-002_it-IT__holo+stamp-30th"
        ])
        #expect((cards[0].foil) == nil)
        #expect((cards[1].foil?.type) == "holo+stamp-30th")
    }

    // A foil pattern in detailed suppresses boolean synthesis too:
    // normal/reverse flags describe the detailed row, not extra rows.
    @Test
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
        #expect((cards.count) == 1)
        #expect((cards.first?.foil?.type) == "holo+foil-cosmos")
    }

    @Test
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
        #expect((cards.count) == 2)
        #expect((cards.last?.foil?.isReverse) == true)
    }

    @Test
    func test_resolveCardType_fallsBackToUnknown() {
        #expect((TCGDexMapper.resolveCardType("Mystery")) == .unknown)
        #expect((TCGDexMapper.resolveCardType(nil)) == .unknown)
        #expect((TCGDexMapper.resolveCardType("Pokemon")) == .pokemon)
    }

    @Test
    func test_damageDTO_decodesIntAndString() throws {
        #expect((try decoder.decode(TCGDexDamageDTO.self, from: Data("100".utf8)).rawValue) == "100")
        #expect((try decoder.decode(TCGDexDamageDTO.self, from: Data("\"30×\"".utf8)).rawValue) == "30×")
        #expect((try decoder.decode(TCGDexDamageDTO.self, from: Data("null".utf8)).rawValue) == nil)
    }

    @Test
    func test_deriveSeriesID_stripsTrailingDigits() {
        #expect((TCGDexMapper.deriveSeriesID(fromSetID: "sv10")) == "sv")
        #expect((TCGDexMapper.deriveSeriesID(fromSetID: "swsh")) == "swsh")
        #expect((TCGDexMapper.deriveSeriesID(fromSetID: "base1")) == "base")
        #expect((TCGDexMapper.deriveSeriesID(fromSetID: "cel25")) == "swsh")
        #expect((TCGDexMapper.deriveSeriesID(fromSetID: "cel25cc")) == "swsh")
        #expect((TCGDexMapper.deriveSeriesID(fromSetID: "30th")) == "me")
        #expect((TCGDexMapper.deriveSeriesID(fromSetID: "30th-c")) == "me")
        #expect((TCGDexMapper.deriveSeriesID(fromSetID: "mee")) == "me")
        #expect((TCGDexMapper.deriveSeriesID(fromSetID: "me06")) == "me")
        #expect((TCGDexMapper.deriveSeriesID(fromSetID: "swsh9tg")) == "swsh")
    }
}

private func assertSV01PinecoPricing(
    _ pricing: CardPricing,
    language: CardLanguage,
    file: StaticString = #filePath,
    line: UInt = #line
) throws {
    #expect((pricing.variantID) == "sv01-001_en-US", sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((pricing.language) == language, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((pricing.sourceProvider) == .tcgDex, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((pricing.refreshedAt) == "2026-06-27T21:03:49.996Z", sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    let cardmarket = try #require(pricing.entries.first { $0.market == .cardmarket && $0.variant == nil }, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((cardmarket.currencyCode) == "EUR", sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((cardmarket.productID) == "702298", sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((cardmarket.low) == 0.02, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((cardmarket.average) == 3.68, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((cardmarket.trend) == 7.44, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    let normal = try #require(pricing.entries.first { $0.market == .tcgPlayer && $0.variant == "normal" }, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((normal.currencyCode) == "USD", sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((normal.productID) == "487828", sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((normal.low) == 0.01, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((normal.mid) == 0.15, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((normal.high) == 19.98, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((normal.marketPrice) == 0.08, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    let reverse = try #require(pricing.entries.first { $0.market == .tcgPlayer && $0.variant == "reverse-holofoil" }, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
    #expect((reverse.marketPrice) == 0.16, sourceLocation: SourceLocation(fileID: #fileID, filePath: String(describing: file), line: Int(line), column: 1))
}
