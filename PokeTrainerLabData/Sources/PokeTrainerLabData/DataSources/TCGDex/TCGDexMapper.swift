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

    static func mapSeries(
        dtos: [TCGDexSeriesDTO],
        setCountsBySeriesID: [String: Int] = [:]
    ) -> [Series] {
        dtos.enumerated().compactMap { index, dto -> Series? in
            guard let name = dto.name.nonEmpty ?? dto.id.nonEmpty else { return nil }
            let numberOfSet = setCountsBySeriesID[dto.id] ?? dto.numberOfSet ?? 0
            return Series(id: dto.id, name: name, numberOfSet: numberOfSet, sortOrder: index)
        }
    }

    static func countSetsBySeriesID(_ entries: [TCGDexSetListEntryDTO]) -> [String: Int] {
        entries.reduce(into: [:]) { partialResult, entry in
            partialResult[deriveSeriesID(fromSetID: entry.id), default: 0] += 1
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
        // The detail payload also lists every card: never report a
        // total below the cards actually present upstream.
        let listedCount = detail.cards?.count ?? 0
        let totalCount = max(detail.cardCount?.total ?? 0, detail.cardCount?.official ?? 0, listedCount)
        let recordsCount = detail.cardCount?.official ?? totalCount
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
            hash: setFingerprint(
                id: id, name: name, recordsCount: recordsCount, totalCount: totalCount,
                logo: detail.logo, symbol: detail.symbol
            ),
            logoURL: logoURL(
                localized: detail.logo, seriesID: seriesID, setID: id,
                derivedExtension: derivedBrandingExtension(logo: detail.logo, symbol: detail.symbol)
            ),
            symbolURL: symbolURL(
                provided: detail.symbol, seriesID: seriesID, setID: id,
                derivedExtension: derivedBrandingExtension(logo: detail.logo, symbol: detail.symbol)
            ),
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
        let totalCount = max(entry.cardCount?.total ?? 0, entry.cardCount?.official ?? 0)
        let recordsCount = entry.cardCount?.official ?? totalCount
        let seriesID = deriveSeriesID(fromSetID: entry.id)
        return CardSet(
            id: entry.id,
            code: entry.id,
            name: name,
            abbreviation: entry.id.uppercased(),
            language: language,
            recordsCount: recordsCount,
            totalCount: totalCount,
            hash: setFingerprint(
                id: entry.id, name: name, recordsCount: recordsCount, totalCount: totalCount,
                logo: entry.logo, symbol: entry.symbol
            ),
            logoURL: logoURL(
                localized: entry.logo, seriesID: seriesID, setID: entry.id,
                derivedExtension: derivedBrandingExtension(logo: entry.logo, symbol: entry.symbol)
            ),
            symbolURL: symbolURL(
                provided: entry.symbol, seriesID: seriesID, setID: entry.id,
                derivedExtension: derivedBrandingExtension(logo: entry.logo, symbol: entry.symbol)
            ),
            seriesID: seriesID,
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
        mapCards(
            englishDetail: englishDetail, localizedDetail: localizedDetail,
            language: language, fallbackSetCode: fallbackSetCode,
            fallbackSetAbbreviation: fallbackSetAbbreviation
        ).first
    }

    /// One row per physical variant. Descriptors come from the English
    /// detail only (detailed types are localised upstream); the primary
    /// variant keeps the legacy variantID so existing ownership, decks
    /// and pricing stay attached without a migration.
    static func mapCards(
        englishDetail: TCGDexCardDetailDTO,
        localizedDetail: TCGDexCardDetailDTO,
        language: CardLanguage,
        fallbackSetCode: String,
        fallbackSetAbbreviation: String
    ) -> [PokemonCard] {
        guard let baseID = englishDetail.id?.nonEmpty else { return [] }
        let englishName = englishDetail.name?.nonEmpty ?? baseID
        let cardType = resolveCardType(englishDetail.category)
        let baseIdentity = buildIdentity(
            baseID: baseID, englishName: englishName,
            language: language, cardType: cardType
        )
        let setCode = englishDetail.set?.id?.nonEmpty ?? fallbackSetCode
        let descriptors = printingDescriptors(englishDetail, baseVariantID: baseIdentity.variantID, setCode: setCode)
        return descriptors.compactMap { row in
            let identity = row.id == baseIdentity.variantID ? baseIdentity : CardIdentity(
                variantID: row.id,
                functionalCardID: baseIdentity.functionalCardID,
                deckLimitID: baseIdentity.deckLimitID,
                localizedNameKey: baseIdentity.localizedNameKey,
                archetypeID: baseIdentity.archetypeID
            )
            return makeCard(
                englishDetail: englishDetail, localizedDetail: localizedDetail,
                language: language, fallbackSetCode: fallbackSetCode,
                fallbackSetAbbreviation: fallbackSetAbbreviation,
                identity: identity, foil: PrintingFinishCorrections.shared.foil(
                    row.descriptor.foil, provider: .tcgDex, language: language, setCode: setCode, variantID: row.id
                )
            )
        }
    }

    private struct VariantDescriptor {
        var type: String
        /// Slug components after the type (subtype/stamp/foil/size).
        let suffixParts: [String]
        /// Detailed row carried a stamp or a foil pattern.
        let hasStampOrFoil: Bool
        var cardmarketIDs: Set<Int> = []
        var cardTraderIDs: Set<Int> = []
        var tcgPlayerIDs: Set<Int> = []

        var slug: String { ([type] + suffixParts).joined(separator: "+") }
        var foil: CardFoil? { TCGDexMapper.foil(type: type, slug: slug) }
        var specialness: Int { suffixParts.count + (type == "normal" ? 0 : 1) }
        var productIDs: [String: Set<Int>] {
            ["cardmarket": cardmarketIDs, "tcgplayer": tcgPlayerIDs, "cardtrader": cardTraderIDs].filter { !$0.value.isEmpty }
        }

        func variantID(base: String, offset: Int) -> String {
            offset == 0 ? base : "\(base)__\(slug)"
        }
    }

    /// Reuse the exact variant normalization, promotions and ordering from
    /// catalog import. A non-nil empty map deliberately blocks guessing.
    static func cardmarketProductIDsByPrinting(
        _ detail: TCGDexCardDetailDTO, baseVariantID: String
    ) -> [String: Int]? {
        exactProductIDsByPrinting(detail, baseVariantID: baseVariantID, ids: \.cardmarketIDs)
    }

    static func cardTraderBlueprintIDsByPrinting(
        _ detail: TCGDexCardDetailDTO, baseVariantID: String
    ) -> [String: Int]? {
        exactProductIDsByPrinting(detail, baseVariantID: baseVariantID, ids: \.cardTraderIDs)
    }

    private static func exactProductIDsByPrinting(
        _ detail: TCGDexCardDetailDTO, baseVariantID: String, ids: KeyPath<VariantDescriptor, Set<Int>>
    ) -> [String: Int]? {
        guard detail.variantsDetailed != nil else { return nil }
        var result: [String: Int] = [:]
        let setCode = detail.set?.id?.nonEmpty ?? detail.id?.split(separator: "-").dropLast().joined(separator: "-") ?? ""
        for row in printingDescriptors(detail, baseVariantID: baseVariantID, setCode: setCode) {
            let candidates = row.descriptor[keyPath: ids]
            if candidates.count == 1, let id = candidates.first, id > 0 { result[row.id] = id }
        }
        return result
    }

    /// Bind marketplace evidence to the exact canonical printing. If the
    /// same third-party ID occurs on distinct finishes it cannot prove the
    /// selected finish, even if the marketplace groups them into one product.
    static func cardTraderEvidence(_ detail: TCGDexCardDetailDTO,
                                   reference: CardTraderCardReference) -> CardTraderMappingEvidence? {
        guard let base = reference.tcgDexBaseVariantID, let language = reference.language,
              detail.id == reference.tcgDexRemoteID, detail.set?.id == reference.setCode,
              let localID = detail.localId,
              MatchCardTraderBlueprintUseCase.normalizeCollectorNumber(localID)
                == MatchCardTraderBlueprintUseCase.normalizeCollectorNumber(reference.collectorNumber) else { return nil }
        let descriptors = printingDescriptors(detail, baseVariantID: base, setCode: reference.setCode)
        func unique(_ ids: KeyPath<VariantDescriptor, Set<Int>>) -> Int? {
            guard let map = exactProductIDsByPrinting(detail, baseVariantID: base, ids: ids),
                  let value = map[reference.variantID], map.values.filter({ $0 == value }).count == 1,
                  descriptors.filter({ $0.descriptor[keyPath: ids].contains(value) }).count == 1
            else { return nil }
            return value
        }
        let knownUniquePrinting = descriptors.count == 1 && descriptors.first?.id == reference.variantID
        return CardTraderMappingEvidence(
            variantID: reference.variantID, language: language, canonicalName: detail.name?.nonEmpty,
            canonicalSetName: detail.set?.name?.nonEmpty, blueprintID: unique(\.cardTraderIDs),
            cardmarketID: cardmarketIdentityUnverified(detail) ? nil : unique(\.cardmarketIDs),
            tcgPlayerID: unique(\.tcgPlayerIDs),
            permitsNameNumberAutomatic: knownUniquePrinting
        )
    }

    private struct PrintingDescriptor {
        var id: String
        var descriptor: VariantDescriptor
    }

    /// Keep a verified historical generic reverse ID if the upstream later
    /// publishes the explicit foil. Pricing uses these same IDs. If both raw
    /// descriptors survive with different product IDs, do not collapse them.
    private static func printingDescriptors(
        _ detail: TCGDexCardDetailDTO, baseVariantID: String, setCode: String
    ) -> [PrintingDescriptor] {
        var rows = variantDescriptors(detail).enumerated().map { index, descriptor in
            PrintingDescriptor(id: descriptor.variantID(base: baseVariantID, offset: index), descriptor: descriptor)
        }
        let language = CardLanguage.japanese
        let legacyID = baseVariantID + "__reverse"
        guard baseVariantID.hasSuffix("_\(language.identifier)"),
              let correction = PrintingFinishCorrections.shared.entry(language: language, setCode: setCode, variantID: legacyID),
              let explicitIndex = rows.firstIndex(where: { correction.matchesExplicit($0.descriptor.slug) }) else { return rows }
        let explicit = rows[explicitIndex].descriptor.productIDs
        let known = correction.providerProducts.mapValues(Set.init)
        let common = Set(explicit.keys).intersection(known.keys)
        guard common.allSatisfy({ explicit[$0] == known[$0] }) else { return rows }
        if let genericIndex = rows.firstIndex(where: { $0.descriptor.slug == correction.fromType }) {
            let generic = rows[genericIndex].descriptor.productIDs
            let shared = Set(generic.keys).intersection(explicit.keys)
            guard !shared.isEmpty, shared.allSatisfy({ generic[$0] == explicit[$0] }) else { return rows }
            var merged = rows[explicitIndex].descriptor
            merged.cardmarketIDs.formUnion(rows[genericIndex].descriptor.cardmarketIDs)
            merged.cardTraderIDs.formUnion(rows[genericIndex].descriptor.cardTraderIDs)
            merged.tcgPlayerIDs.formUnion(rows[genericIndex].descriptor.tcgPlayerIDs)
            rows[explicitIndex] = PrintingDescriptor(id: legacyID, descriptor: merged)
            rows.remove(at: genericIndex)
        } else {
            rows[explicitIndex].id = legacyID
        }
        return rows
    }

    private static func mergeDescriptor(
        _ descriptor: VariantDescriptor, into descriptors: inout [VariantDescriptor], positions: inout [String: Int]
    ) {
        if let position = positions[descriptor.slug] {
            descriptors[position].cardmarketIDs.formUnion(descriptor.cardmarketIDs)
            descriptors[position].cardTraderIDs.formUnion(descriptor.cardTraderIDs)
            descriptors[position].tcgPlayerIDs.formUnion(descriptor.tcgPlayerIDs)
        } else {
            positions[descriptor.slug] = descriptors.count
            descriptors.append(descriptor)
        }
    }

    private static func variantDescriptors(
        _ detail: TCGDexCardDetailDTO
    ) -> [VariantDescriptor] {
        var descriptors: [VariantDescriptor] = []
        var positions: [String: Int] = [:]
        func append(_ descriptor: VariantDescriptor) {
            mergeDescriptor(descriptor, into: &descriptors, positions: &positions)
        }
        for entry in detail.variantsDetailed ?? [] {
            guard let rawType = entry.type?.nonEmpty else { continue }
            let type = slugComponent(rawType)
            var suffixParts: [String] = []
            if let subtype = entry.subtype?.nonEmpty {
                suffixParts.append("subtype-\(slugComponent(subtype))")
            }
            let stamps = (entry.stamp ?? []).sorted().filter { !$0.isEmpty }
            for stamp in stamps {
                suffixParts.append("stamp-\(slugComponent(stamp))")
            }
            if let foilPattern = entry.foil?.nonEmpty {
                suffixParts.append("foil-\(slugComponent(foilPattern))")
            }
            if let size = entry.size?.nonEmpty, slugComponent(size) != "standard" {
                suffixParts.append("size-\(slugComponent(size))")
            }
            append(VariantDescriptor(
                type: type,
                suffixParts: suffixParts,
                hasStampOrFoil: !stamps.isEmpty || entry.foil?.nonEmpty != nil,
                cardmarketIDs: entry.cardmarketIDSources,
                cardTraderIDs: Set([entry.thirdParty?.cardtrader].compactMap { $0 }),
                tcgPlayerIDs: Set([entry.thirdParty?.tcgplayer].compactMap { $0 })
            ))
        }
        let flags = detail.variants
        if descriptors.contains(where: \.hasStampOrFoil) {
            // Detailed rows with a stamp/foil already describe the real
            // physical variants; the boolean flags describe those same
            // rows, so they must not synthesise phantom plain variants.
            // 30th Celebration: detailed is a single `normal` + stamp
            // `30th` row while flags say normal+holo — that is ONE real
            // variant, a holo with the 30th stamp. Fold the flag into
            // the stamped/foil `normal` row instead of adding plain
            // `normal` and plain `holo` rows beside it.
            if flags?.holo == true, !descriptors.contains(where: { $0.type == "holo" }) {
                for index in descriptors.indices
                where descriptors[index].type == "normal" && descriptors[index].hasStampOrFoil {
                    descriptors[index].type = "holo"
                }
            } else if flags?.reverse == true,
                      !descriptors.contains(where: { $0.type == "reverse" }) {
                for index in descriptors.indices
                where descriptors[index].type == "normal" && descriptors[index].hasStampOrFoil {
                    descriptors[index].type = "reverse"
                }
            }
            // Upgrading can collide with an existing row (e.g. a real
            // holo+stamp row beside the stamped normal one): dedupe,
            // keeping first occurrence order for the stable sort below.
            let promoted = descriptors
            descriptors.removeAll(keepingCapacity: true)
            positions.removeAll(keepingCapacity: true)
            for descriptor in promoted {
                append(descriptor)
            }
        } else {
            // Boolean flags fill gaps when detailed entries are absent
            // or incomplete (e.g. reverse:true with only a normal
            // detailed row) — but only when no detailed row carries a
            // stamp/foil (handled above).
            if flags?.normal == true, !descriptors.contains(where: { $0.slug == "normal" }) {
                append(VariantDescriptor(type: "normal", suffixParts: [], hasStampOrFoil: false))
            }
            if flags?.reverse == true,
               !descriptors.contains(where: { $0.slug == "reverse" }) {
                append(VariantDescriptor(type: "reverse", suffixParts: [], hasStampOrFoil: false))
            }
            if flags?.holo == true, !descriptors.contains(where: { $0.slug.hasPrefix("holo") }) {
                append(VariantDescriptor(type: "holo", suffixParts: [], hasStampOrFoil: false))
            }
        }
        if descriptors.isEmpty {
            var suffixParts: [String] = []
            if flags?.firstEdition == true { suffixParts.append("stamp-1st-edition") }
            if flags?.wPromo == true { suffixParts.append("stamp-w-promo") }
            append(VariantDescriptor(
                type: "normal", suffixParts: suffixParts,
                hasStampOrFoil: !suffixParts.isEmpty
            ))
        }
        // Primary first: least special, stable for equal specialness.
        return descriptors.enumerated()
            .sorted { ($0.element.specialness, $0.offset) < ($1.element.specialness, $1.offset) }
            .map(\.element)
    }

    private static func foil(type: String, slug: String) -> CardFoil? {
        switch type {
        case "normal": return slug == "normal" ? nil : CardFoil(type: slug)
        case "reverse": return CardFoil(type: slug, mask: "reverse")
        default: return CardFoil(type: slug)
        }
    }

    private static func slugComponent(_ raw: String) -> String {
        raw.lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: "_", with: "-")
    }

    private static func makeCard(
        englishDetail: TCGDexCardDetailDTO,
        localizedDetail: TCGDexCardDetailDTO,
        language: CardLanguage,
        fallbackSetCode: String,
        fallbackSetAbbreviation: String,
        identity: CardIdentity,
        foil: CardFoil?
    ) -> PokemonCard? {
        guard let baseID = englishDetail.id?.nonEmpty else { return nil }
        let setCode = englishDetail.set?.id?.nonEmpty ?? fallbackSetCode
        let englishName = englishDetail.name?.nonEmpty ?? baseID
        let cardType = resolveCardType(englishDetail.category)

        // Image: prefer the localized URL (language-scoped path, e.g. /it/sv/sv10/001)
        // and fall back to the English URL only when the localized one is absent.
        // Some sets (verified `mep`, 2026-12-20) publish no `image` field in
        // any language while the English asset exists on the CDN at the
        // canonical path, so derive it; a genuine miss stays a placeholder
        // and failures are not negatively cached. Japanese sets are a
        // separate catalog and never fall back to an English printing.
        let imageBase = localizedDetail.image?.nonEmpty ?? englishDetail.image?.nonEmpty
            ?? derivedImageBase(setCode: setCode, localId: englishDetail.localId, language: language)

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
            illustrator: englishDetail.illustrator?.nonEmpty ?? localizedDetail.illustrator?.nonEmpty,
            foil: foil,
            ruleIdentity: buildRuleIdentity(englishDetail: englishDetail),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex, rawSubtype: englishDetail.trainerType?.nonEmpty),
            images: RecoveredCatalogArtwork.images(
                upstream: imageBase.flatMap { URL(string: "\($0)/high.webp") },
                provider: .tcgDex, set: setCode,
                number: englishDetail.localId ?? "", language: language, variantID: identity.variantID
            ),
            pokemonDetails: mapPokemonDetails(dto: englishDetail, cardType: cardType),
            trainerDetails: mapTrainerDetails(dto: englishDetail, cardType: cardType),
            energyDetails: mapEnergyDetails(dto: englishDetail, cardType: cardType),
            rules: mapRules(englishDetail: englishDetail, localizedDetail: localizedDetail)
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
        let deckLimitID = "decklimit_\(cardType.rawValue)_\(canonicalName)"
        return CardIdentity(
            variantID: "\(baseID)_\(language.identifier)",
            functionalCardID: "tcgdex_func_\(canonicalName)",
            deckLimitID: deckLimitID,
            localizedNameKey: "tcgdex_loc_\(cardType.rawValue)_\(canonicalName)",
            archetypeID: MalieReprintIndex.archetypeID(baseID: baseID, deckLimitID: deckLimitID, language: language)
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

    private static let suffixMarks: [String: CardRuleMark] = [
        "ex": .pokemonEx,
        "gx": .pokemonGX,
        "v": .pokemonV,
        "vmax": .pokemonVMAX,
        "vstar": .pokemonVSTAR
    ]

    private static let stageMarks: [String: CardRuleMark] = [
        "mega": .megaPokemonEx,
        "vmax": .pokemonVMAX,
        "vstar": .pokemonVSTAR
    ]

    static func buildRuleIdentity(englishDetail: TCGDexCardDetailDTO) -> CardRuleIdentity {
        var marks: Set<CardRuleMark> = []
        if let suffix = englishDetail.suffix?.lowercased(), let mark = suffixMarks[suffix] {
            marks.insert(mark)
        }
        if let stage = englishDetail.stage?.lowercased(), let mark = stageMarks[stage] {
            marks.insert(mark)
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
            retreatCost: dto.retreat,
            dexIDs: dto.dexId ?? [],
            evolvesFrom: dto.evolveFrom?.nonEmpty,
            resistances: (dto.resistances ?? []).compactMap(mapWeakness)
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

    static func mapRules(
        englishDetail: TCGDexCardDetailDTO,
        localizedDetail: TCGDexCardDetailDTO
    ) -> [CardRuleBlock] {
        var rules: [CardRuleBlock] = []
        if resolveCardType(englishDetail.category) == .pokemon {
            if let description = localizedDetail.description?.nonEmpty {
                rules.append(.textBox(CardTextBox(kind: "flavor", text: description)))
            }
            if let effect = localizedDetail.effect?.nonEmpty {
                rules.append(.textBox(CardTextBox(kind: "effect", text: effect)))
            }
        } else if let effect = (localizedDetail.description?.nonEmpty ?? localizedDetail.effect?.nonEmpty) {
            rules.append(.textBox(CardTextBox(kind: "effect", text: effect)))
        }
        for (index, localizedAttack) in (localizedDetail.attacks ?? []).enumerated() {
            guard let name = localizedAttack.name?.nonEmpty else { continue }
            let englishAttack = englishDetail.attacks?.indices.contains(index) == true
                ? englishDetail.attacks?[index]
                : nil
            rules.append(.attack(CardAttack(
                name: name,
                text: localizedAttack.effect?.nonEmpty,
                cost: (englishAttack?.cost ?? localizedAttack.cost ?? []).map { EnergyType(rawValue: $0.uppercased()) },
                damage: (englishAttack?.damage?.rawValue ?? localizedAttack.damage?.rawValue)?.nonEmpty.map { raw in
                    CardDamage(amount: Int(raw), rawValue: raw)
                }
            )))
        }
        for ability in localizedDetail.abilities ?? [] {
            guard let name = ability.name?.nonEmpty else { continue }
            rules.append(.ability(CardAbility(name: name, text: ability.effect?.nonEmpty)))
        }
        return rules
    }

    // MARK: - Series helpers

    /// TCGDex set ids usually start with a letter prefix that names their
    /// series (`sv01` → `sv`, `swsh10` → `swsh`). Strip trailing digits to
    /// reconstruct it. Exceptions verified against the detail payload's
    /// `serie.id` (2026-12-19): `cel25`/`cel25cc` belong to `swsh`, and
    /// `30th`/`30th-c`/`mee`/`mep` to `me` — without this the derived
    /// branding path points at a series segment that does not exist.
    static func deriveSeriesID(fromSetID setID: String) -> String {
        switch setID {
        case "cel25", "cel25cc": return "swsh"
        case "30th", "30th-c", "mee", "mep": return "me"
        default:
            let prefix = setID.prefix(while: { $0.isLetter })
            return prefix.isEmpty ? setID : String(prefix)
        }
    }

    /// Deterministic fingerprint of everything about a set that the
    /// collection UI caches against (counts, branding). It becomes
    /// `CardSet.hash`, so upstream changes invalidate computed
    /// expansion metadata instead of leaving a stale counter behind.
    /// Previously the hash was always empty and metadata computed
    /// before a download (zero slots) never expired.
    static func setFingerprint(
        id: String, name: String, recordsCount: Int, totalCount: Int,
        logo: String?, symbol: String?
    ) -> String {
        [id, name, String(recordsCount), String(totalCount), logo ?? "", symbol ?? ""]
            .joined(separator: "|")
    }

    /// Extension for a derived branding path. When upstream
    /// provides neither logo nor symbol the asset upload is
    /// incomplete: it may exist only as PNG (`30th` logo/symbol
    /// are PNG-only in it/en/fr/de/es/pt/univ, webp 404, verified
    /// 2026-12-19) or not at all yet (`me06`, `30th-c`, Trainer
    /// Galleries). Deriving `.png` marks the set so
    /// `CardSet.brandingURLCandidates` tries webp then PNG, plus
    /// the parent set for subsets; failures are not negatively
    /// cached, so the chain hooks up the day the asset appears.
    static func derivedBrandingExtension(logo: String?, symbol: String?) -> String {
        logo?.nonEmpty == nil && symbol?.nonEmpty == nil ? "png" : "webp"
    }

    /// Localised logo when upstream provides one; otherwise the
    /// English asset path. Some sets have no localised logo at all
    /// (`sv10.5b`/`sv10.5w` in Italian).
    /// `CardSet.brandingURLCandidates` orders the full fallback
    /// chain (localised -> English -> symbol -> parent) for display.
    static func logoURL(
        localized: String?, seriesID: String, setID: String, derivedExtension: String = "webp"
    ) -> String? {
        if let localized = localized?.nonEmpty {
            return appendWebPIfNeeded(localized)
        }
        return "https://assets.tcgdex.net/en/\(seriesID)/\(setID)/logo.\(derivedExtension)"
    }

    /// Provided symbol, otherwise the universal asset path (same
    /// rationale as `logoURL(localized:seriesID:setID:derivedExtension:)`).
    static func symbolURL(
        provided: String?, seriesID: String, setID: String, derivedExtension: String = "webp"
    ) -> String? {
        if let provided = provided?.nonEmpty {
            return appendWebPIfNeeded(provided)
        }
        return "https://assets.tcgdex.net/univ/\(seriesID)/\(setID)/symbol.\(derivedExtension)"
    }

    /// TCGDex CDN logo and symbol URLs are base paths without an extension
    /// (e.g. `https://assets.tcgdex.net/it/sv/sv10/logo`). The server returns
    /// HTML if accessed as-is; appending `.webp` gives the actual image file.
    /// Card images use a different format (`/high.webp` subpath) and must NOT
    /// go through this helper.
    /// Canonical English CDN path for a card whose payload carries no
    /// `image` (see `makeCard`). Nil for the Japanese catalog and for
    /// payloads without a collector number to build the path from.
    static func derivedImageBase(setCode: String, localId: String?, language: CardLanguage) -> String? {
        guard !language.identifier.hasPrefix("ja"), let localId = localId?.nonEmpty else { return nil }
        let seriesID = deriveSeriesID(fromSetID: setCode)
        return "https://assets.tcgdex.net/en/\(seriesID)/\(setCode)/\(localId)"
    }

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
