import Testing
@testable import PokeTrainerLab

@Suite("TCGDexCardMapper")
struct TCGDexCardMapperTests {

    // MARK: - Card type resolution

    @Test func mapsPokemon() {
        let dto = makeDTO(category: "Pokemon")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.cardType == .pokemon)
    }

    @Test func mapsTrainer() {
        let dto = makeDTO(category: "Trainer")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.cardType == .trainer)
    }

    @Test func mapsEnergy() {
        let dto = makeDTO(category: "Energy")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.cardType == .energy)
    }

    @Test func unknownCategoryMapsToUnknown() {
        let dto = makeDTO(category: nil)
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.cardType == .unknown)
    }

    // MARK: - Identity

    @Test func variantIDIsSet() {
        let dto = makeDTO()
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.identity.variantID == "base1_4")
        #expect(card.id == "base1_4")
    }

    @Test func deckLimitIDDerivedFromLocalizedName() {
        let dto = makeDTO(name: "Charizard")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.identity.deckLimitID == "decklimit_pokemon_charizard_en-US")
    }

    @Test func deckLimitIDIsStableAcrossFoilVariants() {
        // Two foil variants of the same printing must collapse to the same deck-limit bucket
        // so 4-copy deck rules are enforced correctly. Regression guard for §5.1.
        let dto = makeDTO(name: "Charizard")
        let regular = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        let holo = TCGDexCardMapper.map(
            dto,
            variantID: "base1_4_rv",
            setCode: "base1",
            foil: CardFoil(type: "holo", mask: nil)
        )
        #expect(regular.identity.deckLimitID == holo.identity.deckLimitID)
    }

    @Test func archetypeIDIsNil() {
        let dto = makeDTO()
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.identity.archetypeID == nil)
    }

    @Test func functionalIDStripsRvSuffix() {
        let dto = makeDTO()
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4_rv", setCode: "base1")
        #expect(card.identity.functionalCardID == "base1_4")
    }

    @Test func functionalIDStrips1edSuffix() {
        let dto = makeDTO()
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4_1ed", setCode: "base1")
        #expect(card.identity.functionalCardID == "base1_4")
    }

    @Test func functionalIDUnchangedForBaseVariant() {
        let dto = makeDTO()
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.identity.functionalCardID == "base1_4")
    }

    // MARK: - Source metadata

    @Test func sourceProviderIsTCGDex() {
        let dto = makeDTO()
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.sourceMetadata.provider == .tcgDex)
    }

    // MARK: - Pokemon details

    @Test func mapsHPAndTypes() {
        let dto = makeDTO(category: "Pokemon", hp: 60, types: ["Fire", "Water"])
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.pokemonDetails?.hp == 60)
        #expect(card.pokemonDetails?.types.contains(.fire) == true)
        #expect(card.pokemonDetails?.types.contains(.water) == true)
    }

    @Test func energyTypeIsUppercasedBeforeParsing() {
        let dto = makeDTO(category: "Pokemon", types: ["fire"])
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.pokemonDetails?.types.first == .fire)
    }

    @Test func pokemonDetailsNilForTrainer() {
        let dto = makeDTO(category: "Trainer")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.pokemonDetails == nil)
    }

    @Test func mapsRetreat() {
        let dto = makeDTO(category: "Pokemon", retreat: 2)
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.pokemonDetails?.retreatCost == 2)
    }

    // MARK: - Energy details

    @Test func normalEnergyTypeIsBasic() {
        let dto = makeDTO(category: "Energy", energyType: "Normal")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.energyDetails?.kind == .basic)
    }

    @Test func specialEnergyTypeIsSpecial() {
        let dto = makeDTO(category: "Energy", energyType: "Special")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.energyDetails?.kind == .special)
    }

    @Test func energyDetailsNilForPokemon() {
        let dto = makeDTO(category: "Pokemon")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.energyDetails == nil)
    }

    // MARK: - Foil

    @Test func foilParameterOverridesDTOVariants() {
        let dto = makeDTO(variants: TCGDexVariantsDTO(normal: true, holo: nil, reverse: nil, firstEdition: nil, wPromo: nil))
        let foil = CardFoil(type: "reverseHolo", mask: "reverse")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4_rv", setCode: "base1", foil: foil)
        #expect(card.foil?.type == "reverseHolo")
    }

    @Test func holoOnlyCardGetsFoilFromDTO() {
        let dto = makeDTO(variants: TCGDexVariantsDTO(normal: nil, holo: true, reverse: nil, firstEdition: nil, wPromo: nil))
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1", foil: nil)
        #expect(card.foil?.type == "holo")
    }

    // MARK: - Rule identity

    @Test func exSuffixMapsToEX() {
        let dto = makeDTO(category: "Pokemon", suffix: "ex")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.ruleIdentity.marks.contains(.pokemonEx) == true)
    }

    @Test func megaStageMapsToPokemonEx() {
        let dto = makeDTO(category: "Pokemon", stage: "MEGA")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.ruleIdentity.marks.contains(.megaPokemonEx) == true)
    }

    // MARK: - Rules / Attacks

    @Test func attacksAreMappedToRules() {
        let attacks = [
            TCGDexAttackDTO(name: "Tackle", cost: ["Colorless"], damage: "20", effect: nil)
        ]
        let dto = makeDTO(category: "Pokemon", attacks: attacks)
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        let attackRules = card.rules.compactMap { if case .attack(let attack) = $0 { return attack } else { return nil } }
        #expect(attackRules.count == 1)
        #expect(attackRules.first?.name == "Tackle")
    }

    @Test func abilityIsMappedToRules() {
        let abilities = [TCGDexAbilityDTO(type: "Ability", name: "Flash Fire", effect: "Absorb Fire energy.")]
        let dto = makeDTO(category: "Pokemon", abilities: abilities)
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        let abilityRules = card.rules.compactMap { if case .ability(let ability) = $0 { return ability } else { return nil } }
        #expect(abilityRules.first?.name == "Flash Fire")
    }

    // MARK: - Collector number

    @Test func collectorNumberMapsFromLocalId() {
        let dto = makeDTO(localId: "42")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_42", setCode: "base1")
        #expect(card.collectorNumber.full == "42")
        #expect(card.collectorNumber.numeric == 42)
    }

    // MARK: - Image URL

    @Test func imageURLIsParsedFromDTO() {
        let dto = makeDTO(image: "https://assets.tcgdex.net/en/base/base1/4/high.png")
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.images.front != nil)
    }

    @Test func nilImageURLProducesNilFront() {
        let dto = makeDTO(image: nil)
        let card = TCGDexCardMapper.map(dto, variantID: "base1_4", setCode: "base1")
        #expect(card.images.front == nil)
    }

    // MARK: - Helpers

    private func makeDTO(
        localId: String = "4",
        name: String = "Charizard",
        image: String? = "https://assets.tcgdex.net/en/base/base1/4/high.png",
        category: String? = "Pokemon",
        hp: Int? = 120,
        types: [String]? = ["Fire"],
        stage: String? = nil,
        suffix: String? = nil,
        retreat: Int? = 3,
        regulationMark: String? = nil,
        rarity: String? = "Rare Holo",
        trainerType: String? = nil,
        energyType: String? = nil,
        variants: TCGDexVariantsDTO? = nil,
        attacks: [TCGDexAttackDTO]? = nil,
        abilities: [TCGDexAbilityDTO]? = nil
    ) -> TCGDexCardDTO {
        TCGDexCardDTO(
            id: "base1-\(localId)",
            localId: localId,
            name: name,
            image: image,
            effect: nil,
            category: category,
            hp: hp,
            types: types,
            evolveFrom: nil,
            stage: stage,
            suffix: suffix,
            description: nil,
            retreat: retreat,
            regulationMark: regulationMark,
            rarity: rarity,
            illustrator: nil,
            trainerType: trainerType,
            energyType: energyType,
            variants: variants,
            attacks: attacks,
            abilities: abilities,
            weaknesses: nil,
            resistances: nil,
            legal: nil,
            set: nil
        )
    }
}
