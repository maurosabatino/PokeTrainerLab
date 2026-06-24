import Foundation
import PokeTrainerLabDomain

/// Defensive mapper that converts TCGDex DTOs into Domain types.
///
/// Single-language output by design: each call produces one `PokemonCard` for
/// a specific `CardLanguage`. The caller invokes the mapper once per language
/// it cares about; the resulting `PokemonCard`s have distinct `variantID`s
/// (because language is part of the physical printing identity) but share the
/// SAME canonical `deckLimitID` / `functionalCardID` — that's the key that lets
/// deck validation count a Charizard-IT and a Charizard-EN as the same card.
///
/// Rules:
/// - Missing fields tolerated everywhere. Use empty strings or `nil` rather than throwing.
/// - Unknown enum values fall back to `.unknown` — never crash on upstream surprises.
/// - All identity strings derived deterministically from input so the same card
///   produces identical IDs across runs (no `UUID()`).
enum TCGDexMapper {

    // MARK: - Series

    static func mapSeries(dtos: [TCGDexSeriesDTO]) -> [Series] {
        dtos.enumerated().compactMap { index, dto -> Series? in
            guard let name = dto.name.nonEmpty ?? dto.id.nonEmpty else { return nil }
            return Series(id: dto.id, name: name, numberOfSet: dto.numberOfSet, sortOrder: index)
        }
    }

    // MARK: - Sets

    /// Maps a full set-detail DTO into a `CardSet`. This is the preferred path
    /// because the detail endpoint carries abbreviation, legal flags, releaseDate
    /// and accurate card counts — none of which are in the list endpoint.
    static func mapSetFromDetail(
        _ detail: TCGDexSetDetailDTO,
        language: CardLanguage,
        sortOrder: Int,
        fallbackID: String
    ) -> CardSet {
        let id = detail.id.nonEmpty ?? fallbackID
        let seriesID = detail.serie?.id?.nonEmpty ?? deriveSeriesID(fromSetID: id)
        let name = detail.name?.nonEmpty ?? id
        let abbreviation = detail.abbreviation?.official?.nonEmpty ?? id.uppercased()
        let recordsCount = detail.cardCount?.official ?? detail.cardCount?.total ?? 0
        let totalCount = detail.cardCount?.total ?? detail.cardCount?.official ?? 0
        let legalStandard = detail.legal?.standard ?? false
        let legalExpanded = detail.legal?.expanded ?? false
        return CardSet(
            id: id,
            code: id,
            name: name,
            abbreviation: abbreviation,
            language: language,
            recordsCount: recordsCount,
            totalCount: totalCount,
            releaseDate: detail.releaseDate?.nonEmpty,
            legalStandard: legalStandard,
            legalExpanded: legalExpanded,
            logoURL: detail.logo?.nonEmpty.map(appendWebPIfNeeded),
            symbolURL: detail.symbol?.nonEmpty.map(appendWebPIfNeeded),
            seriesID: seriesID,
            sortOrder: sortOrder
        )
    }

    /// Lightweight fallback when the detail fetch fails — uses list-entry fields only.
    /// `abbreviation` will be `UPPER(id)` which is wrong for many sets; callers
    /// should prefer `mapSetFromDetail` whenever the network is available.
    static func mapSet(
        _ entry: TCGDexSetListEntryDTO,
        language: CardLanguage,
        sortOrder: Int = 0
    ) -> CardSet {
        let name = entry.name?.nonEmpty ?? entry.id
        let recordsCount = entry.cardCount?.official ?? entry.cardCount?.total ?? 0
        let totalCount = entry.cardCount?.total ?? entry.cardCount?.official ?? 0
        return CardSet(
            id: entry.id,
            code: entry.id,
            name: name,
            abbreviation: entry.id.uppercased(),
            language: language,
            recordsCount: recordsCount,
            totalCount: totalCount,
            logoURL: entry.logo?.nonEmpty.map(appendWebPIfNeeded),
            symbolURL: entry.symbol?.nonEmpty.map(appendWebPIfNeeded),
            seriesID: deriveSeriesID(fromSetID: entry.id),
            sortOrder: sortOrder
        )
    }

    // MARK: - Cards

    /// Materialises one `PokemonCard` for the requested language.
    ///
    /// `englishDetail` is required: carries canonical identity fields (cardType,
    /// regulationMark, deckLimitID) that must be identical across all locales.
    ///
    /// `localizedDetail` carries the player-visible content in the requested
    /// language: card name, image URL, attack text, ability text, rarity, HP.
    /// Pass `englishDetail` again when language == english (no extra request needed).
    static func mapCard(
        englishDetail: TCGDexCardDetailDTO,
        localizedDetail: TCGDexCardDetailDTO,
        language: CardLanguage,
        fallbackSetCode: String,
        fallbackSetAbbreviation: String
    ) -> PokemonCard? {
        guard let baseID = englishDetail.id?.nonEmpty else { return nil }
        let setCode = englishDetail.set?.id?.nonEmpty ?? fallbackSetCode
        let englishName = englishDetail.name?.nonEmpty ?? baseID
        let cardType = resolveCardType(englishDetail.category)
        let identity = buildIdentity(
            baseID: baseID,
            englishName: englishName,
            language: language,
            cardType: cardType
        )

        // Image: prefer the localized URL (language-scoped path, e.g. /it/sv/sv10/001)
        // and fall back to the English URL only when the localized one is absent.
        let imageBase = localizedDetail.image?.nonEmpty ?? englishDetail.image?.nonEmpty

        return PokemonCard(
            id: identity.variantID,
            identity: identity,
            name: localizedDetail.name?.nonEmpty ?? englishName,
            cardType: cardType,
            language: language,
            setCode: setCode,
            setAbbreviation: fallbackSetAbbreviation,
            setIcon: nil,
            regulationMark: englishDetail.regulationMark?.nonEmpty,
            collectorNumber: mapCollectorNumber(localId: englishDetail.localId, fallback: baseID),
            rarity: localizedDetail.rarity?.nonEmpty.map { CardRarity(designation: $0) },
            foil: nil,
            ruleIdentity: buildRuleIdentity(englishDetail: englishDetail),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(
                front: imageBase.flatMap { URL(string: "\($0)/high.webp") }
            ),
            pokemonDetails: mapPokemonDetails(dto: localizedDetail, cardType: cardType),
            trainerDetails: mapTrainerDetails(dto: localizedDetail, cardType: cardType),
            energyDetails: mapEnergyDetails(dto: localizedDetail, cardType: cardType),
            rules: mapRules(dto: localizedDetail)
        )
    }

    // MARK: - Identity

    /// `variantID` includes the language so IT and EN copies of the same card
    /// are distinct rows in `card` (and have independent ownership). `deckLimitID`
    /// and `functionalCardID` come from canonical English name — they MUST be
    /// the same across languages for deck-validation invariants to hold.
    static func buildIdentity(
        baseID: String,
        englishName: String,
        language: CardLanguage,
        cardType: CardType
    ) -> CardIdentity {
        let canonicalName = normalizeCanonical(englishName)
        return CardIdentity(
            variantID: "\(baseID)_\(language.identifier)",
            functionalCardID: "tcgdex_func_\(canonicalName)",
            deckLimitID: "decklimit_\(cardType.rawValue)_\(canonicalName)",
            localizedNameKey: "tcgdex_loc_\(cardType.rawValue)_\(canonicalName)"
        )
    }

    static func normalizeCanonical(_ name: String) -> String {
        name
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Field mappers

    static func resolveCardType(_ raw: String?) -> CardType {
        switch raw?.lowercased() {
        case "pokemon", "pokémon": return .pokemon
        case "trainer": return .trainer
        case "energy": return .energy
        default: return .unknown
        }
    }

    static func mapCollectorNumber(localId: String?, fallback: String) -> CollectorNumber {
        let full = localId?.nonEmpty ?? fallback
        return CollectorNumber(
            full: full,
            numerator: full,
            denominator: "",
            numeric: Int(full)
        )
    }

    static func buildRuleIdentity(englishDetail: TCGDexCardDetailDTO) -> CardRuleIdentity {
        var marks: Set<CardRuleMark> = []
        switch englishDetail.suffix?.lowercased() {
        case "ex": marks.insert(.pokemonEx)
        case "gx": marks.insert(.pokemonGX)
        case "v": marks.insert(.pokemonV)
        case "vmax": marks.insert(.pokemonVMAX)
        case "vstar": marks.insert(.pokemonVSTAR)
        default: break
        }
        switch englishDetail.stage?.lowercased() {
        case "mega": marks.insert(.megaPokemonEx)
        case "vmax": marks.insert(.pokemonVMAX)
        case "vstar": marks.insert(.pokemonVSTAR)
        default: break
        }
        if englishDetail.trainerType?.lowercased() == "ace spec" {
            marks.insert(.aceSpec)
        }
        let name = englishDetail.name?.lowercased() ?? ""
        if name.contains("radiant") { marks.insert(.radiant) }
        if name.contains("prism star") { marks.insert(.prismStar) }
        return CardRuleIdentity(marks: marks)
    }

    static func mapPokemonDetails(dto: TCGDexCardDetailDTO, cardType: CardType) -> PokemonDetails? {
        guard cardType == .pokemon else { return nil }
        return PokemonDetails(
            stage: dto.stage?.nonEmpty,
            stageText: nil,
            hp: dto.hp,
            types: (dto.types ?? []).map { EnergyType(rawValue: $0.uppercased()) },
            weakness: mapWeakness(dto.weaknesses?.first),
            retreatCost: dto.retreat
        )
    }

    static func mapTrainerDetails(dto: TCGDexCardDetailDTO, cardType: CardType) -> TrainerDetails? {
        guard cardType == .trainer else { return nil }
        return TrainerDetails(
            subtype: TrainerSubtype(rawValue: dto.trainerType),
            rawSubtype: dto.trainerType?.nonEmpty
        )
    }

    static func mapEnergyDetails(dto: TCGDexCardDetailDTO, cardType: CardType) -> EnergyDetails? {
        guard cardType == .energy else { return nil }
        let kind: EnergyCardKind
        switch dto.energyType?.lowercased() {
        case "normal": kind = .basic
        case "special": kind = .special
        default: kind = .unknown
        }
        return EnergyDetails(kind: kind)
    }

    static func mapWeakness(_ dto: TCGDexWeaknessDTO?) -> CardWeakness? {
        guard let dto else { return nil }
        let type = EnergyType(rawValue: dto.type?.uppercased())
        let (op, amount) = parseWeaknessValue(dto.value)
        return CardWeakness(types: [type], operatorSymbol: op, amount: amount)
    }

    static func parseWeaknessValue(_ value: String?) -> (String?, Int?) {
        guard let value else { return (nil, nil) }
        for op in ["×", "÷", "+", "-"] where value.contains(op) {
            let parts = value.components(separatedBy: op)
            let numStr = parts.last?.trimmingCharacters(in: .whitespaces) ?? ""
            return (op, Int(numStr))
        }
        return (nil, Int(value))
    }

    static func mapRules(dto: TCGDexCardDetailDTO) -> [CardRuleBlock] {
        var rules: [CardRuleBlock] = []
        if let effect = dto.description?.nonEmpty {
            rules.append(.textBox(CardTextBox(kind: "effect", name: nil, text: effect)))
        }
        for attack in dto.attacks ?? [] {
            guard let name = attack.name?.nonEmpty else { continue }
            rules.append(.attack(CardAttack(
                name: name,
                text: attack.effect?.nonEmpty,
                cost: (attack.cost ?? []).map { EnergyType(rawValue: $0.uppercased()) },
                damage: attack.damage?.rawValue?.nonEmpty.map { raw in
                    CardDamage(amount: Int(raw), rawValue: raw)
                }
            )))
        }
        for ability in dto.abilities ?? [] {
            guard let name = ability.name?.nonEmpty else { continue }
            rules.append(.ability(CardAbility(name: name, text: ability.effect?.nonEmpty)))
        }
        return rules
    }

    // MARK: - Series helpers

    /// TCGDex set ids usually start with a letter prefix that names their
    /// series (`sv01` → `sv`, `swsh10` → `swsh`). Strip trailing digits to
    /// reconstruct it. Sets with no digit suffix (`base1`, `xy1`) still resolve
    /// because the alphabetic prefix is unambiguous.
    static func deriveSeriesID(fromSetID setID: String) -> String {
        let prefix = setID.prefix(while: { $0.isLetter })
        return prefix.isEmpty ? setID : String(prefix)
    }

    /// TCGDex CDN logo and symbol URLs are base paths without an extension
    /// (e.g. `https://assets.tcgdex.net/it/sv/sv10/logo`). The server returns
    /// HTML if accessed as-is; appending `.webp` gives the actual image file.
    /// Card images use a different format (`/high.webp` subpath) and must NOT
    /// go through this helper.
    static func appendWebPIfNeeded(_ urlString: String) -> String {
        let known = [".webp", ".png", ".jpg", ".jpeg"]
        guard !known.contains(where: urlString.hasSuffix) else { return urlString }
        return urlString + ".webp"
    }
}

extension Optional where Wrapped == TCGDexDamageDTO {
    var rawValueOrNil: String? { self?.rawValue }
}

extension String {
    /// Returns `nil` when trimmed value would be empty. Lets callers replace
    /// `if let x = dto.x, !x.isEmpty` with `dto.x?.nonEmpty`.
    fileprivate var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
