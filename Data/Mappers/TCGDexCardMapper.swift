import Foundation

enum TCGDexCardMapper {
    static func map(
        _ dto: TCGDexCardDTO,
        variantID: String,
        setCode: String,
        language: CardLanguage = CardLanguage(identifier: "en-US"),
        abbreviation: String = "",
        foil: CardFoil? = nil
    ) -> PokemonCard {
        let cardType = resolveCardType(dto.category)
        let localizedNameKey = makeLocalizedNameKey(name: dto.name, cardType: cardType, language: language)
        let deckLimitID = makeDeckLimitID(name: dto.name, cardType: cardType, language: language)

        let identity = CardIdentity(
            variantID: variantID,
            functionalCardID: functionalID(from: variantID),
            deckLimitID: deckLimitID,
            localizedNameKey: localizedNameKey,
            archetypeID: nil
        )

        let sourceMetadata = CardSourceMetadata(provider: .tcgDex, rawTags: [], rawSubtype: dto.trainerType)

        return PokemonCard(
            id: variantID,
            identity: identity,
            name: dto.name,
            cardType: cardType,
            language: language,
            setCode: setCode,
            setAbbreviation: abbreviation,
            setIcon: nil,
            regulationMark: dto.regulationMark,
            collectorNumber: CollectorNumber(
                full: dto.localId,
                numerator: dto.localId,
                denominator: "",
                numeric: Int(dto.localId)
            ),
            rarity: dto.rarity.map { CardRarity(designation: $0, icon: nil) },
            foil: foil ?? resolveBaseFoil(dto),
            ruleIdentity: resolveRuleIdentity(dto),
            sourceMetadata: sourceMetadata,
            images: CardImages(front: dto.image.flatMap { URL(string: "\($0)/high.webp") }, foil: nil, etch: nil),
            pokemonDetails: mapPokemonDetails(dto, cardType: cardType),
            trainerDetails: mapTrainerDetails(dto, cardType: cardType),
            energyDetails: mapEnergyDetails(dto, cardType: cardType),
            rules: mapRules(dto)
        )
    }

    // MARK: - Private helpers

    private static func resolveCardType(_ category: String?) -> CardType {
        switch category {
        case "Pokemon":  return .pokemon
        case "Trainer":  return .trainer
        case "Energy":   return .energy
        default:         return .unknown
        }
    }

    private static func makeLocalizedNameKey(name: String, cardType: CardType, language: CardLanguage) -> String {
        ["localized", cardType.rawValue, normalizedPlayableName(name), language.identifier].joined(separator: "_")
    }

    // Mirrors MalieCardMapper.deckLimitID so the same card mapped from either source
    // ends up in the same deck-copy-limit bucket. See §5.1 in CODE_AUDIT.md.
    private static func makeDeckLimitID(name: String, cardType: CardType, language: CardLanguage) -> String {
        ["decklimit", cardType.rawValue, normalizedPlayableName(name), language.identifier].joined(separator: "_")
    }

    private static func normalizedPlayableName(_ name: String) -> String {
        name
            .normalizedForSearch
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: "’", with: "'")
    }

    private static func functionalID(from variantID: String) -> String {
        for suffix in ["_rv", "_1ed"] where variantID.hasSuffix(suffix) {
            return String(variantID.dropLast(suffix.count))
        }
        return variantID
    }

    private static func resolveBaseFoil(_ dto: TCGDexCardDTO) -> CardFoil? {
        guard let variants = dto.variants else { return nil }
        if variants.holo == true && variants.normal != true {
            return CardFoil(type: "holo", mask: nil)
        }
        return nil
    }

    private static func resolveRuleIdentity(_ dto: TCGDexCardDTO) -> CardRuleIdentity {
        var marks = Set<CardRuleMark>()
        let normalizedName = dto.name.lowercased()

        switch dto.suffix {
        case "EX", "ex": marks.insert(.pokemonEx)
        case "GX":        marks.insert(.pokemonGX)
        case "V":         marks.insert(.pokemonV)
        case "VMAX":      marks.insert(.pokemonVMAX)
        case "VSTAR":     marks.insert(.pokemonVSTAR)
        default: break
        }

        switch dto.stage {
        case "MEGA":  marks.insert(.megaPokemonEx)
        case "VMAX":  marks.insert(.pokemonVMAX)
        case "VSTAR": marks.insert(.pokemonVSTAR)
        default: break
        }

        if dto.trainerType == "Ace Spec" { marks.insert(.aceSpec) }
        if normalizedName.contains("prism star") { marks.insert(.prismStar) }

        return CardRuleIdentity(marks: marks)
    }

    private static func mapPokemonDetails(_ dto: TCGDexCardDTO, cardType: CardType) -> PokemonDetails? {
        guard cardType == .pokemon else { return nil }
        return PokemonDetails(
            stage: dto.stage,
            stageText: nil,
            hp: dto.hp,
            types: (dto.types ?? []).map { EnergyType(rawValue: $0.uppercased()) },
            weakness: mapWeakness(dto.weaknesses?.first),
            retreatCost: dto.retreat
        )
    }

    private static func mapWeakness(_ dto: TCGDexWeaknessDTO?) -> CardWeakness? {
        guard let dto else { return nil }
        let energyType = EnergyType(rawValue: dto.type.uppercased())
        let (opSymbol, amount) = parseWeaknessValue(dto.value)
        return CardWeakness(types: [energyType].compactMap { $0 }, operatorSymbol: opSymbol, amount: amount)
    }

    private static func parseWeaknessValue(_ value: String?) -> (String?, Int?) {
        guard let value else { return (nil, nil) }
        let operators = ["×", "÷", "+", "-"]
        for op in operators where value.contains(op) {
            let parts = value.components(separatedBy: op)
            let numStr = parts.last?.trimmingCharacters(in: .whitespaces) ?? ""
            return (op, Int(numStr))
        }
        return (nil, Int(value))
    }

    private static func mapTrainerDetails(_ dto: TCGDexCardDTO, cardType: CardType) -> TrainerDetails? {
        guard cardType == .trainer else { return nil }
        return TrainerDetails(
            subtype: TrainerSubtype(rawValue: dto.trainerType),
            rawSubtype: dto.trainerType
        )
    }

    private static func mapEnergyDetails(_ dto: TCGDexCardDTO, cardType: CardType) -> EnergyDetails? {
        guard cardType == .energy else { return nil }
        let kind: EnergyCardKind
        switch dto.energyType {
        case "Normal":   kind = .basic
        case "Special":  kind = .special
        default:
            let name = dto.name.lowercased()
            if name.contains("basic") || name.contains("base") {
                kind = .basic
            } else if name.contains("special") {
                kind = .special
            } else {
                kind = .unknown
            }
        }
        return EnergyDetails(kind: kind)
    }

    private static func mapRules(_ dto: TCGDexCardDTO) -> [CardRuleBlock] {
        var rules: [CardRuleBlock] = []

        if let effect = dto.effect {
            rules.append(.textBox(CardTextBox(kind: "effect", name: nil, text: effect)))
        }

        for attack in dto.attacks ?? [] {
            rules.append(.attack(CardAttack(
                name: attack.name,
                text: attack.effect,
                cost: (attack.cost ?? []).map { EnergyType(rawValue: $0.uppercased()) },
                damage: attack.damage.map { CardDamage(amount: Int($0), rawValue: $0) }
            )))
        }

        for ability in dto.abilities ?? [] {
            rules.append(.ability(CardAbility(
                name: ability.name,
                text: ability.effect
            )))
        }

        return rules
    }
}
