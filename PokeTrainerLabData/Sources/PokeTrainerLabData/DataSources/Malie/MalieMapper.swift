import Foundation
import PokeTrainerLabDomain

/// Defensive mapper for Malie payloads. Same single-language output convention
/// as `TCGDexMapper` — each call produces one `PokemonCard` for the requested
/// language with canonical identity fields derived from the English copy.
enum MalieMapper {

    // MARK: - Series

    static func mapSeries(from index: MalieSetIndexDTO) -> [Series] {
        var seriesIDs: Set<String> = []
        for entries in index.setsByLanguage.values {
            for entry in entries {
                if let path = entry.path?.nonEmpty {
                    let code = extractSetCode(fromPath: path)
                    seriesIDs.insert(deriveSeriesID(fromSetCode: code))
                }
            }
        }
        return seriesIDs.sorted().enumerated().compactMap { index, id -> Series? in
            guard !id.isEmpty else { return nil }
            return Series(id: id, name: id.uppercased(), numberOfSet: seriesIDs.count, sortOrder: index)
        }
    }

    // MARK: - Sets

    /// Builds `CardSet`s for the requested language from the Malie index.
    /// One CardSet per set code that has an entry in the requested language.
    static func mapSets(from index: MalieSetIndexDTO, language: CardLanguage) -> [CardSet] {
        guard let entries = entries(for: language, in: index) else {
            return []
        }

        return entries
            .compactMap { makeSetCandidate(from: $0, language: language) }
            .sorted { lhs, rhs in
                lhs.code.localizedStandardCompare(rhs.code) == .orderedAscending
            }
            .enumerated()
            .map { sortOrder, candidate in
                CardSet(
                    id: "\(candidate.code)_\(language.identifier)",
                    code: candidate.code,
                    name: normalizeSetName(candidate.name),
                    abbreviation: candidate.abbreviation,
                    language: language,
                    recordsCount: candidate.recordsCount,
                    resourcePath: candidate.resourcePath,
                    hash: candidate.hash,
                    seriesID: deriveSeriesID(fromSetCode: candidate.code),
                    sortOrder: sortOrder
                )
            }
    }

    private static func entries(
        for language: CardLanguage,
        in index: MalieSetIndexDTO
    ) -> [MalieSetIndexEntryDTO]? {
        index.setsByLanguage
            .first { normalizeLanguage($0.key) == language.identifier }?
            .value
    }

    private static func makeSetCandidate(
        from entry: MalieSetIndexEntryDTO,
        language: CardLanguage
    ) -> SetCandidate? {
        guard let path = entry.path?.nonEmpty else { return nil }

        let code = extractSetCode(fromPath: path)
        guard !code.isEmpty else { return nil }

        return SetCandidate(
            code: code,
            name: entry.name?.nonEmpty ?? code,
            abbreviation: entry.abbr?.nonEmpty ?? code.uppercased(),
            recordsCount: entry.num ?? 0,
            resourcePath: path,
            hash: entry.hash ?? ""
        )
    }
    
    private static func normalizeSetName(_ raw: String) -> String {
        let withoutHTML = raw.replacingOccurrences(
            of: "<[^>]+>",
            with: "",
            options: .regularExpression
        )

        let normalizedSpaces = withoutHTML
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        let parts = normalizedSpaces
            .components(separatedBy: " - ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return parts.last ?? normalizedSpaces
    }

    private struct SetCandidate {
        let code: String
        let name: String
        let abbreviation: String
        let recordsCount: Int
        let resourcePath: String
        let hash: String
    }

    // MARK: - Cards

    /// Merges English + localised card payloads into single-language Domain
    /// `PokemonCard`s. English payloads anchor canonical identity; localised
    /// payloads provide display fields (name, attack/ability text, rarity, …).
    /// Cards present in the localised payload but missing from English are
    /// dropped — the canonical identity would be ungrounded otherwise.
    static func mapCards(
        englishCards: [MalieCardDTO],
        localizedCards: [MalieCardDTO],
        language: CardLanguage,
        setCode: String,
        setAbbreviation: String
    ) -> [PokemonCard] {
        let englishByKey = Dictionary(
            englishCards.compactMap { dto -> (String, MalieCardDTO)? in
                guard let key = canonicalKey(for: dto, setCode: setCode) else { return nil }
                return (key, dto)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let localizedByKey = Dictionary(
            localizedCards.compactMap { dto -> (String, MalieCardDTO)? in
                guard let key = canonicalKey(for: dto, setCode: setCode) else { return nil }
                return (key, dto)
            },
            uniquingKeysWith: { first, _ in first }
        )
        return englishByKey.compactMap { key, english -> PokemonCard? in
            let localized = localizedByKey[key] ?? english
            return makeCard(CardMappingInput(
                key: key,
                english: english,
                localized: localized,
                language: language,
                setCode: setCode,
                setAbbreviation: setAbbreviation
            ))
        }
    }

    // MARK: - Helpers

    static func normalizeLanguage(_ raw: String) -> String {
        switch raw.lowercased() {
        case "en-us", "en-gb", "en": return "en-US"
        case "it-it", "it": return "it-IT"
        case "de-de", "de": return "de-DE"
        case "fr-fr", "fr": return "fr-FR"
        case "es-es", "es": return "es-ES"
        case "pt-br", "pt-pt", "pt": return "pt-BR"
        default: return raw
        }
    }

    static func extractSetCode(fromPath path: String) -> String {
        let file = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        if let dot = file.firstIndex(of: ".") {
            return String(file[..<dot])
        }
        return file
    }

    static func deriveSeriesID(fromSetCode code: String) -> String {
        let prefix = code.prefix(while: { $0.isLetter })
        return prefix.isEmpty ? code : String(prefix)
    }

    static func canonicalKey(for dto: MalieCardDTO, setCode: String) -> String? {
        if let tcgl = dto.ext?.tcgl?.cardID?.nonEmpty { return tcgl }
        let collector = dto.collectorNumber?.full?.nonEmpty
            ?? dto.collectorNumber?.numerator?.nonEmpty
        if let name = dto.name?.nonEmpty, let collector {
            let foilSig = [dto.foil?.type, dto.foil?.mask].compactMap { $0?.nonEmpty }.joined(separator: "_")
            return [setCode, collector, name, foilSig].filter { !$0.isEmpty }.joined(separator: "|")
        }
        return nil
    }

    /// Typed input for `makeCard`: one named value instead of six parameters.
    struct CardMappingInput {
        let key: String
        let english: MalieCardDTO
        let localized: MalieCardDTO
        let language: CardLanguage
        let setCode: String
        let setAbbreviation: String
    }

    static func makeCard(_ input: CardMappingInput) -> PokemonCard? {
        let english = input.english
        let localized = input.localized
        guard let englishName = english.name?.nonEmpty else { return nil }
        let cardType = resolveCardType(english.cardType)
        let canonicalName = TCGDexMapper.normalizeCanonical(englishName)
        let archetypeID = english.ext?.tcgl?.archetypeID?.nonEmpty
        // baseID := variantID without language suffix. Prefer the upstream
        // tcgl cardID — it's the closest thing to a stable Malie key.
        let baseID = english.ext?.tcgl?.cardID?.nonEmpty ?? input.key
        let identity = CardIdentity(
            variantID: "\(baseID)_\(input.language.identifier)",
            functionalCardID: archetypeID.map { "malie_arch_\($0)" } ?? "malie_func_\(canonicalName)",
            deckLimitID: "decklimit_\(cardType.rawValue)_\(canonicalName)",
            localizedNameKey: "malie_loc_\(cardType.rawValue)_\(canonicalName)",
            archetypeID: archetypeID
        )

        return PokemonCard(
            id: identity.variantID,
            identity: identity,
            name: localized.name?.nonEmpty ?? englishName,
            cardType: cardType,
            language: input.language,
            setCode: input.setCode,
            setAbbreviation: input.setAbbreviation,
            setIcon: localized.setIcon?.nonEmpty ?? english.setIcon?.nonEmpty,
            regulationMark: english.regulationMark?.nonEmpty,
            collectorNumber: mapCollectorNumber(dto: english.collectorNumber, fallback: baseID),
            rarity: localized.rarity?.designation?.nonEmpty.map { CardRarity(designation: $0) },
            foil: mapFoil(english.foil),
            ruleIdentity: CardRuleIdentity(),
            sourceMetadata: CardSourceMetadata(
                provider: .malie,
                rawTags: english.tags ?? [],
                rawSubtype: english.subtype?.nonEmpty
            ),
            images: CardImages(
                front: (localized.images?.front?.nonEmpty ?? english.images?.front?.nonEmpty).flatMap(URL.init(string:)),
                foil: (localized.images?.foil?.nonEmpty ?? english.images?.foil?.nonEmpty).flatMap(URL.init(string:)),
                etch: (localized.images?.etch?.nonEmpty ?? english.images?.etch?.nonEmpty).flatMap(URL.init(string:))
            ),
            pokemonDetails: cardType == .pokemon
                ? PokemonDetails(
                    stage: english.stage?.nonEmpty,
                    stageText: localized.stageText?.nonEmpty,
                    hp: english.hp,
                    types: (english.types ?? []).map { EnergyType(rawValue: $0.uppercased()) },
                    weakness: mapWeakness(english.weakness),
                    retreatCost: english.retreat
                )
                : nil,
            trainerDetails: mapTrainerDetails(english: english, cardType: cardType),
            energyDetails: mapEnergyDetails(english: english, cardType: cardType),
            rules: mapRules(textBlocks: localized.text)
        )
    }

    static func resolveCardType(_ raw: String?) -> CardType {
        switch raw?.lowercased() {
        case "pokemon", "pokémon": return .pokemon
        case "trainer": return .trainer
        case "energy": return .energy
        default: return .unknown
        }
    }

    static func mapCollectorNumber(dto: MalieCollectorNumberDTO?, fallback: String) -> CollectorNumber {
        guard let dto else {
            return CollectorNumber(full: fallback, numerator: fallback, denominator: "", numeric: nil)
        }
        let full = dto.full?.nonEmpty ?? dto.numerator?.nonEmpty ?? fallback
        return CollectorNumber(
            full: full,
            numerator: dto.numerator?.nonEmpty ?? full,
            denominator: dto.denominator?.nonEmpty ?? "",
            numeric: (dto.numerator?.nonEmpty).flatMap { Int($0) }
        )
    }

    static func mapFoil(_ dto: MalieFoilDTO?) -> CardFoil? {
        guard let dto, let type = dto.type?.nonEmpty else { return nil }
        return CardFoil(type: type, mask: dto.mask?.nonEmpty)
    }

    static func mapWeakness(_ dto: MalieWeaknessDTO?) -> CardWeakness? {
        guard let dto else { return nil }
        return CardWeakness(
            types: (dto.types ?? []).map { EnergyType(rawValue: $0.uppercased()) },
            operatorSymbol: dto.operatorSymbol?.nonEmpty,
            amount: dto.amount
        )
    }

    static func mapTrainerDetails(english: MalieCardDTO, cardType: CardType) -> TrainerDetails? {
        guard cardType == .trainer else { return nil }
        return TrainerDetails(
            subtype: TrainerSubtype(rawValue: english.subtype),
            rawSubtype: english.subtype?.nonEmpty
        )
    }

    static func mapEnergyDetails(english: MalieCardDTO, cardType: CardType) -> EnergyDetails? {
        guard cardType == .energy else { return nil }
        let kind: EnergyCardKind
        switch english.subtype?.lowercased() {
        case "basic": kind = .basic
        case "special": kind = .special
        default: kind = .unknown
        }
        return EnergyDetails(kind: kind)
    }

    static func mapRules(textBlocks: [MalieCardTextDTO]?) -> [CardRuleBlock] {
        guard let textBlocks else { return [] }
        return textBlocks.compactMap { block -> CardRuleBlock? in
            switch block.type?.lowercased() {
            case "attack":
                guard let name = block.name?.nonEmpty else { return nil }
                return .attack(CardAttack(
                    name: name,
                    text: block.value?.nonEmpty,
                    cost: (block.cost ?? []).map { EnergyType(rawValue: $0.uppercased()) },
                    damage: mapDamage(block.damage)
                ))
            case "ability", "ancient_trait", "pokemon_power":
                guard let name = block.name?.nonEmpty else { return nil }
                return .ability(CardAbility(name: name, text: block.value?.nonEmpty))
            case "text_box":
                return .textBox(CardTextBox(kind: "text_box", name: block.name?.nonEmpty, text: block.value?.nonEmpty))
            case "reminder":
                return .reminder(CardTextBox(kind: "reminder", name: block.name?.nonEmpty, text: block.value?.nonEmpty))
            default:
                return nil
            }
        }
    }

    static func mapDamage(_ dto: MalieCardDamage?) -> CardDamage? {
        guard let dto, dto.amount != nil || dto.suffix?.nonEmpty != nil else { return nil }
        let rawValue = dto.amount.map { "\($0)\(dto.suffix?.nonEmpty ?? "")" } ?? dto.suffix?.nonEmpty
        return CardDamage(amount: dto.amount, rawValue: rawValue)
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
