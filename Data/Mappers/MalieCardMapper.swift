import Foundation
import OSLog

enum MalieCardMapper {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "app", category: "MalieCardMapper")
    static func map(_ dto: MalieCardDTO, setAbbreviation: String = "") -> PokemonCard {
        let cardType = CardType(rawValue: dto.cardType)
        let tcgl = dto.ext?.tcgl
        let variantID = tcgl?.cardID ?? fallbackID(for: dto)
        let sourceMetadata = mapSourceMetadata(dto)

        return PokemonCard(
            id: variantID,
            identity: mapIdentity(
                dto: dto,
                cardType: cardType,
                variantID: variantID,
                tcgl: tcgl
            ),
            name: dto.name,
            cardType: cardType,
            language: CardLanguage(identifier: dto.language ?? CardLanguage.unknown.identifier),
            setCode: tcgl?.key ?? "unknown",
            setAbbreviation: setAbbreviation,
            setIcon: dto.setIcon,
            regulationMark: dto.regulationMark,
            collectorNumber: mapCollectorNumber(dto.collectorNumber),
            rarity: mapRarity(dto.rarity),
            foil: mapFoil(dto.foil),
            ruleIdentity: mapRuleIdentity(
                dto: dto,
                sourceMetadata: sourceMetadata
            ),
            sourceMetadata: sourceMetadata,
            images: mapImages(dto.images),
            pokemonDetails: mapPokemonDetails(dto, cardType: cardType),
            trainerDetails: mapTrainerDetails(dto, cardType: cardType),
            energyDetails: mapEnergyDetails(
                dto,
                cardType: cardType,
                sourceMetadata: sourceMetadata
            ),
            rules: mapRules(dto.text)
        )
    }

    private static func mapIdentity(
        dto: MalieCardDTO,
        cardType: CardType,
        variantID: String,
        tcgl: MalieTCGLExtensionDTO?
    ) -> CardIdentity {
        let localizedNameKey = localizedNameKey(
            dto: dto,
            cardType: cardType
        )

        return CardIdentity(
            variantID: variantID,
            functionalCardID: functionalCardID(
                tcgl: tcgl,
                localizedNameKey: localizedNameKey
            ),
            deckLimitID: deckLimitID(
                dto: dto,
                cardType: cardType
            ),
            localizedNameKey: localizedNameKey,
            archetypeID: tcgl?.archetypeID
        )
    }

    private static func localizedNameKey(
        dto: MalieCardDTO,
        cardType: CardType
    ) -> String {
        [
            "localized",
            cardType.rawValue,
            normalizedPlayableName(dto.name),
            dto.language ?? "unknown"
        ]
        .joined(separator: "_")
    }

    private static func functionalCardID(
        tcgl: MalieTCGLExtensionDTO?,
        localizedNameKey: String
    ) -> String {
        guard let archetypeID = tcgl?.archetypeID, !archetypeID.isEmpty else {
            return "fallback_functional_\(localizedNameKey)"
        }

        return "tcgl_archetype_\(archetypeID)"
    }

    private static func deckLimitID(
        dto: MalieCardDTO,
        cardType: CardType
    ) -> String {
        [
            "decklimit",
            cardType.rawValue,
            normalizedPlayableName(dto.name),
            dto.language ?? "unknown"
        ]
        .joined(separator: "_")
    }

    private static func normalizedPlayableName(_ name: String) -> String {
        name
            .normalizedForSearch
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: "’", with: "'")
    }

    private static func fallbackID(for dto: MalieCardDTO) -> String {
        [
            dto.name,
            dto.collectorNumber.full,
            dto.foil?.type,
            dto.foil?.mask,
            dto.language
        ]
        .compactMap { $0 }
        .joined(separator: "_")
    }

    private static func mapSourceMetadata(_ dto: MalieCardDTO) -> CardSourceMetadata {
        CardSourceMetadata(
            provider: .malie,
            rawTags: dto.tags ?? [],
            rawSubtype: dto.subtype
        )
    }

    private static func mapRuleIdentity(
        dto: MalieCardDTO,
        sourceMetadata: CardSourceMetadata
    ) -> CardRuleIdentity {
        let normalizedTags = Set(sourceMetadata.rawTags.map(\.normalizedForSearch))
        let normalizedName = dto.name.normalizedForSearch
        let normalizedRarity = dto.rarity?.designation.normalizedForSearch
        let normalizedFoil = dto.foil?.type.normalizedForSearch

        var marks = Set<CardRuleMark>()

        if normalizedTags.contains("ace_spec") ||
            normalizedRarity == "ace_spec_rare" ||
            normalizedFoil == "ace_foil"
        {
            marks.insert(.aceSpec)
        }

        if normalizedTags.contains("ex_lower") {
            marks.insert(.pokemonEx)
        }

        if normalizedTags.contains("mega") ||
            normalizedTags.contains("mega_ex") ||
            normalizedName.contains("mega")
        {
            marks.insert(.megaPokemonEx)
        }

        if normalizedTags.contains("radiant") {
            marks.insert(.radiant)
        }

        if normalizedTags.contains("v") {
            marks.insert(.pokemonV)
        }

        if normalizedTags.contains("vmax") {
            marks.insert(.pokemonVMAX)
        }

        if normalizedTags.contains("vstar") {
            marks.insert(.pokemonVSTAR)
        }

        if normalizedTags.contains("gx") {
            marks.insert(.pokemonGX)
        }

        if normalizedTags.contains("ancient") {
            marks.insert(.ancient)
        }

        if normalizedTags.contains("future") {
            marks.insert(.future)
        }

        if normalizedTags.contains("prism_star") {
            marks.insert(.prismStar)
        }

        return CardRuleIdentity(marks: marks)
    }

    private static func mapCollectorNumber(_ dto: MalieCollectorNumberDTO?) -> CollectorNumber {
        let full = dto?.full ?? ""
        let numerator = dto?.numerator ?? full
        let denominator = dto?.denominator ?? ""

        return CollectorNumber(
            full: full,
            numerator: numerator,
            denominator: denominator,
            numeric: dto?.numeric
        )
    }

    private static func mapRarity(_ dto: MalieRarityDTO?) -> CardRarity? {
        guard let dto else {
            return nil
        }

        return CardRarity(
            designation: dto.designation,
            icon: dto.icon
        )
    }

    private static func mapFoil(_ dto: MalieFoilDTO?) -> CardFoil? {
        guard let dto else {
            return nil
        }

        return CardFoil(
            type: dto.type,
            mask: dto.mask
        )
    }

    private static func mapImages(_ dto: MalieImagesDTO?) -> CardImages {
        let preferredImages = dto?.tcgl?.png ?? dto?.tcgl?.jpg ?? dto?.tcgl?.tex

        return CardImages(
            front: preferredImages?.front,
            foil: preferredImages?.foil,
            etch: preferredImages?.etch
        )
    }

    private static func mapPokemonDetails(
        _ dto: MalieCardDTO,
        cardType: CardType
    ) -> PokemonDetails? {
        guard cardType == .pokemon else {
            return nil
        }

        return PokemonDetails(
            stage: dto.stage,
            stageText: dto.stageText,
            hp: dto.hp,
            types: dto.types?.map { EnergyType(rawValue: $0) } ?? [],
            weakness: mapWeakness(dto.weakness),
            retreatCost: dto.retreat
        )
    }

    private static func mapTrainerDetails(
        _ dto: MalieCardDTO,
        cardType: CardType
    ) -> TrainerDetails? {
        guard cardType == .trainer else {
            return nil
        }

        return TrainerDetails(
            subtype: TrainerSubtype(rawValue: dto.subtype),
            rawSubtype: dto.subtype
        )
    }

    private static func mapEnergyDetails(
        _ dto: MalieCardDTO,
        cardType: CardType,
        sourceMetadata: CardSourceMetadata
    ) -> EnergyDetails? {
        guard cardType == .energy else {
            return nil
        }

        return EnergyDetails(
            kind: resolveEnergyKind(
                dto: dto,
                sourceMetadata: sourceMetadata
            )
        )
    }

    private static func resolveEnergyKind(
        dto: MalieCardDTO,
        sourceMetadata: CardSourceMetadata
    ) -> EnergyCardKind {
        let normalizedTags = Set(sourceMetadata.rawTags.map(\.normalizedForSearch))
        let normalizedSubtype = dto.subtype?.normalizedForSearch
        let normalizedName = dto.name.normalizedForSearch

        if normalizedTags.contains("basic") ||
            normalizedTags.contains("basic_energy") ||
            normalizedSubtype == "basic" ||
            normalizedName.contains("basic-energy") ||
            normalizedName.contains("basic energy") ||
            normalizedName.contains("energia-base") ||
            normalizedName.contains("energia base")
        {
            return .basic
        }

        if normalizedTags.contains("special") ||
            normalizedTags.contains("special_energy") ||
            normalizedSubtype == "special" ||
            normalizedName.contains("special-energy") ||
            normalizedName.contains("special energy") ||
            normalizedName.contains("energia-speciale") ||
            normalizedName.contains("energia speciale") ||
            normalizedTags.contains("ace_spec") ||
            dto.rarity?.designation == "ACE_SPEC_RARE" ||
            dto.foil?.type == "ACE_FOIL"
        {
            return .special
        }

        return .unknown
    }

    private static func mapWeakness(_ dto: MalieWeaknessDTO?) -> CardWeakness? {
        guard let dto else {
            return nil
        }

        return CardWeakness(
            types: dto.types?.map { EnergyType(rawValue: $0) } ?? [],
            operatorSymbol: dto.operatorSymbol,
            amount: dto.amount
        )
    }

    private static func mapRules(_ dto: [MalieCardTextDTO]?) -> [CardRuleBlock] {
        dto?.map(mapRule) ?? []
    }

    private static func mapRule(_ dto: MalieCardTextDTO) -> CardRuleBlock {
        switch dto.kind {
        case "ATTACK":
            return .attack(
                CardAttack(
                    name: dto.name ?? "",
                    text: dto.text,
                    cost: dto.cost?.map { EnergyType(rawValue: $0) } ?? [],
                    damage: mapDamage(dto.damage)
                )
            )

        case "ABILITY":
            return .ability(
                CardAbility(
                    name: dto.name ?? "",
                    text: dto.text
                )
            )

        case "EFFECT":
            return .ability(
                CardAbility(
                    name: dto.name ?? "",
                    text: dto.text
                )
            )

        case "RULE_BOX":
            return .textBox(
                CardTextBox(
                    kind: dto.kind,
                    name: dto.name,
                    text: dto.text
                )
            )

        case "TEXT_BOX":
            return .textBox(
                CardTextBox(
                    kind: dto.kind,
                    name: dto.name,
                    text: dto.text
                )
            )

        case "REMINDER":
            return .reminder(
                CardTextBox(
                    kind: dto.kind,
                    name: dto.name,
                    text: dto.text
                )
            )

        default:
            logger.warning("Unknown rule block type '\(dto.kind, privacy: .public)' — update MalieCardMapper.mapRule to handle it")
            return .unknown(
                CardTextBox(
                    kind: dto.kind,
                    name: dto.name,
                    text: dto.text
                )
            )
        }
    }

    private static func mapDamage(_ dto: MalieDamageDTO?) -> CardDamage? {
        guard let dto else {
            return nil
        }

        return CardDamage(
            amount: dto.amount,
            rawValue: dto.rawValue
        )
    }
}
