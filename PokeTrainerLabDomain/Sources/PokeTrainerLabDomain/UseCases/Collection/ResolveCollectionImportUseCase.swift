import Foundation

public struct ResolveCollectionImportUseCase: Sendable {
    public init() {}

    public func language(for locale: String, internationalLanguage: CardLanguage) -> CardLanguage? {
        switch locale.lowercased() {
        case "international": internationalLanguage
        case "en", "en-us", "english": .english
        case "it", "it-it", "italian": CardLanguage(identifier: "it-IT")
        case "fr", "fr-fr", "french": CardLanguage(identifier: "fr-FR")
        case "de", "de-de", "german": CardLanguage(identifier: "de-DE")
        case "es", "es-es", "spanish": CardLanguage(identifier: "es-ES")
        case "pt", "pt-br", "portuguese": CardLanguage(identifier: "pt-BR")
        case "ja", "ja-jp", "japanese", "japan": .japanese
        case "ko", "ko-kr", "korean": .korean
        case "zh", "zh-tw", "zh-cn", "chinese": .chinese
        default: nil
        }
    }

    private struct DexCrosswalk: Decodable, Sendable {
        let schemaVersion: Int
        let entries: [String: String]
    }

    private static let crosswalk: [String: String] = {
        guard let url = Bundle.module.url(forResource: "dex-import-crosswalk-v1", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(DexCrosswalk.self, from: data),
              decoded.schemaVersion == 1 else { return [:] }
        return decoded.entries
    }()

    /// Use the verified exact-printing crosswalk before set aliases. The
    /// imported number must agree with the source ID; the target number
    /// may differ in its provider-specific notation. Never map Japanese
    /// IDs through the English printing namespace.
    public func setCode(for row: CollectionImportRow) -> String? {
        reference(for: row)?.set
    }

    private func reference(for row: CollectionImportRow) -> (set: String, number: String)? {
        let sourceID = row.cardID.lowercased()
        guard let split = sourceID.lastIndex(of: "-") else { return nil }
        var dexSet = String(sourceID[..<split])
        let isJapanese = dexSet.hasPrefix("jpn_") || ["ja", "ja-jp", "japanese", "japan"].contains(row.locale.lowercased())
        if dexSet.hasPrefix("jpn_") { dexSet = String(dexSet.dropFirst(4)) }
        let number = String(sourceID[sourceID.index(after: split)...])
        guard !dexSet.isEmpty, normalizedNumber(number) == normalizedNumber(row.number) else { return nil }
        if !isJapanese, let target = Self.crosswalk[sourceID], let targetSplit = target.lastIndex(of: "-") {
            let set = String(target[..<targetSplit])
            let targetNumber = String(target[target.index(after: targetSplit)...])
            guard !set.isEmpty, !targetNumber.isEmpty else { return nil }
            return (set, targetNumber)
        }
        return (Self.tcgDexSetCode(dexSet), row.number)
    }

    static func tcgDexSetCode(_ dexSet: String) -> String {
        let explicit: [String: String] = [
            "me55": "30th", "me55cc": "30th-c", "cel25c": "cel25cc",
            "uen23": "sve", "mcd24": "2024sv", "mcd23": "2023sv",
            "mcd22": "2022sv", "mcd21": "2021swsh"
        ]
        if let mapped = explicit[dexSet] { return mapped }
        // Half sets written without the dot: sv35, sv105b, me25.
        let halfSets: [String: String] = [
            "sv35": "sv03.5", "sv45": "sv04.5", "sv65": "sv06.5",
            "sv85": "sv08.5", "sv105b": "sv10.5b", "sv105w": "sv10.5w",
            "me25": "me02.5", "swsh35": "swsh3.5", "swsh45": "swsh4.5",
            "swsh105": "swsh10.5", "swsh125": "swsh12.5", "sm35": "sm3.5",
            "sm75": "sm7.5", "sm115": "sm11.5"
        ]
        if let mapped = halfSets[dexSet] { return mapped }
        // Zero-pad single-digit era numbers: sv3 -> sv03, me1 -> me01.
        for prefix in ["sv", "me"] where dexSet.hasPrefix(prefix) {
            let rest = String(dexSet.dropFirst(prefix.count))
            if rest.count == 1, rest.first?.isNumber == true {
                return "\(prefix)0\(rest)"
            }
        }
        return dexSet
    }

    public func execute(
        _ parsed: ParsedCollectionImport, cards: [PokemonCard],
        internationalLanguage: CardLanguage, allowSyntheticVariants: Bool = false
    ) -> CollectionImportPlan {
        let index = Dictionary(grouping: cards) { card in
            key(set: card.setCode, number: card.collectorNumber.numerator, language: card.language)
        }
        var resolved: [String: PokemonCard] = [:]
        var quantities: [String: [String: Int]] = [:]
        var synthetic: Set<String> = []
        var ledgerByKey: [String: LedgerEntry] = [:]
        var issues = parsed.issues
        for row in parsed.rows {
            let detail = [row.cardID, row.setName, row.variant]
                .filter { !$0.isEmpty }.joined(separator: " · ")
            guard let language = language(for: row.locale, internationalLanguage: internationalLanguage) else {
                issues.append(.init(line: row.line, name: row.name, reason: .unsupportedLanguage, detail: detail))
                continue
            }
            guard let reference = reference(for: row),
                  // Japanese/Korean/Chinese printings are tracked on
                  // the catalog (international) printing with the copy
                  // language recorded in ownership, since set codes
                  // and numbering differ in those markets.
                  let matches = index[key(set: reference.set, number: reference.number, language: language)]
                      ?? (language == .japanese
                          ? nil
                          : index[key(set: reference.set, number: reference.number, language: internationalLanguage)]),
                  !matches.isEmpty
            else {
                issues.append(.init(line: row.line, name: row.name, reason: .cardNotFound, detail: detail))
                continue
            }
            let card: PokemonCard
            if let actual = bestVariant(in: matches, named: row.variant) {
                card = actual
            } else if allowSyntheticVariants, let base = primary(in: matches) {
                card = syntheticVariant(of: base, named: row.variant)
                synthetic.insert(card.id)
            } else {
                issues.append(.init(line: row.line, name: row.name, reason: .variantNotFound, detail: detail))
                continue
            }
            resolved[card.id] = card
            quantities[card.id, default: [:]][language.identifier] = Int.saturatedSum(
                [quantities[card.id, default: [:]][language.identifier] ?? 0, row.quantity]
            )
            let entry = ledgerEntry(for: row, card: card)
            if let existing = ledgerByKey[entry.id.uuidString] {
                ledgerByKey[entry.id.uuidString] = LedgerEntry(
                    id: existing.id, variantID: existing.variantID, kind: existing.kind,
                    quantity: Int.saturatedSum([existing.quantity, entry.quantity]),
                    unitPrice: existing.unitPrice, currencyCode: existing.currencyCode,
                    source: existing.source, occurredAt: existing.occurredAt,
                    createdAt: existing.createdAt, note: existing.note
                )
            } else {
                ledgerByKey[entry.id.uuidString] = entry
            }
        }
        return CollectionImportPlan(
            cards: resolved.values.sorted { $0.id < $1.id },
            ownerships: quantities.map { CardOwnership(variantID: $0.key, copiesByLanguage: $0.value) }
                .sorted { $0.id < $1.id },
            issues: issues.sorted { $0.line < $1.line }, skippedRows: parsed.skippedRows,
            totalRows: parsed.totalRows, zeroQuantityRows: parsed.zeroQuantityRows,
            nonCollectionRows: parsed.nonCollectionRows,
            ledgerEntries: ledgerByKey.values.sorted { $0.variantID < $1.variantID },
            syntheticVariantIDs: synthetic.sorted()
        )
    }

    // MARK: - Variant matching

    private func primary(in matches: [PokemonCard]) -> PokemonCard? {
        matches.first { $0.foil == nil } ?? matches.min { $0.id.count < $1.id.count }
    }

    /// Scores catalog printings against the Dex finish label. Real
    /// `variants_detailed` rows win; a label with no convincing
    /// catalog row returns nil instead of silently landing on the
    /// wrong finish.
    private func bestVariant(in matches: [PokemonCard], named name: String) -> PokemonCard? {
        let label = name.normalizedForSearch
        let scored = matches.map { (card: $0, score: score(card: $0, label: label)) }
            .filter { $0.score > 0 }
            .sorted { $0.score > $1.score }
        guard let best = scored.first else { return nil }
        // An exact finish beats a family match; ties at family level
        // are ambiguous and stay unresolved rather than guessed.
        if best.score < 100, scored.count > 1, scored[1].score == best.score {
            return nil
        }
        return best.card
    }

    private func score(card: PokemonCard, label: String) -> Int {
        let slug = variantSlug(card)
        switch label {
        case "holofoil" where isCanonicalCharmanderPromo(card, slug: slug),
             "holo foil" where isCanonicalCharmanderPromo(card, slug: slug):
            return 100
        case "normal":
            return card.foil == nil ? 100 : 0
        case "holo":
            if slug == "holo" { return 100 }
            // Dex calls the foil in 30th Celebration "Holo", even
            // when the catalog encodes the one stamped base printing
            // with a "normal" prefix. Don't invent another printing.
            if isCanonicalAnniversaryStamp(card, slug: slug) { return 95 }
            if slug.hasPrefix("holo+") || slug.hasPrefix("holo-") { return 60 }
            return 0
        case "reverse holo", "reverse":
            if slug == "reverse" { return 100 }
            if slug.hasPrefix("reverse+") { return 60 }
            return 0
        default:
            break
        }
        // Token match for named finishes: "Poké Ball Holo" must find
        // a slug carrying poke-ball, "Expansion Stamp" a stamp row.
        let stopwords: Set<String> = ["holo", "foil", "pokemon", "the"]
        let tokens = label.split(separator: " ").map(String.init)
            .filter { !stopwords.contains($0) }
        guard !tokens.isEmpty else { return 0 }
        let slugTokens = Set(slug.split(whereSeparator: { "+-".contains($0) }).map(String.init))
        let hits = tokens.filter { slugTokens.contains($0) }.count
        if hits == tokens.count { return 90 }
        if label.contains("stamp"), slug.contains("stamp") { return 50 }
        if label.contains("play"), slug.contains("league") || slug.contains("play") { return 50 }
        return 0
    }

    private func isCanonicalCharmanderPromo(_ card: PokemonCard, slug: String) -> Bool {
        card.id == "mep-038_it-IT"
            && card.language == .appDefault
            && card.setCode == "mep"
            && card.collectorNumber.numerator == "038"
            && card.sourceMetadata.provider == .tcgDex
            && slug == "holo"
    }

    private func isCanonicalAnniversaryStamp(_ card: PokemonCard, slug: String) -> Bool {
        card.setCode == "30th"
            && card.sourceMetadata.provider == .tcgDex
            && card.id == "30th-\(card.collectorNumber.numerator)_\(card.language.identifier)"
            && ["normal+stamp-30th-anniversary", "holo+stamp-30th-anniversary"].contains(slug)
    }

    private func variantSlug(_ card: PokemonCard) -> String {
        if let foil = card.foil { return foil.type.normalizedForSearch.replacingOccurrences(of: " ", with: "-") }
        return "normal"
    }

    private func syntheticVariant(of base: PokemonCard, named name: String) -> PokemonCard {
        // Hex preserves arbitrary promotional finish labels without identifier collisions.
        let suffix = name.lowercased().utf8.map { String(format: "%02x", $0) }.joined()
        let id = "\(base.id)__dex_\(suffix)"
        let identity = base.identity
        return PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: identity.functionalCardID, deckLimitID: identity.deckLimitID,
                localizedNameKey: identity.localizedNameKey, archetypeID: identity.archetypeID
            ),
            name: base.name, cardType: base.cardType, language: base.language,
            setCode: base.setCode, setAbbreviation: base.setAbbreviation, setIcon: base.setIcon,
            regulationMark: base.regulationMark, collectorNumber: base.collectorNumber, rarity: base.rarity,
            foil: CardFoil(type: name, mask: name.lowercased() == "reverse holo" ? "reverse" : nil),
            ruleIdentity: base.ruleIdentity, sourceMetadata: base.sourceMetadata, images: base.images,
            pokemonDetails: base.pokemonDetails, trainerDetails: base.trainerDetails,
            energyDetails: base.energyDetails, rules: base.rules
        )
    }

    // MARK: - Ledger

    /// Opening balance for imported copies. The Dex price is the
    /// exported value, recorded as such — never presented as the
    /// price paid. Deterministic id: re-import is a no-op.
    private func ledgerEntry(for row: CollectionImportRow, card: PokemonCard) -> LedgerEntry {
        let priceKey = row.priceEUR.map { String(format: "%.2f", $0) } ?? "none"
        let identity = "dex-import|\(card.id)|\(priceKey)|\(row.notes.joined(separator: "|"))"
        var noteParts = ["Dex CSV import"]
        if !row.category.isEmpty { noteParts.append(row.category) }
        if row.priceEUR != nil { noteParts.append("Dex exported value, not necessarily price paid") }
        noteParts.append(contentsOf: row.notes)
        return LedgerEntry(
            id: Self.deterministicUUID(identity), variantID: card.id, kind: .correction,
            quantity: row.quantity, unitPrice: row.priceEUR,
            currencyCode: row.priceEUR == nil ? nil : "EUR",
            source: "Dex CSV", note: noteParts.joined(separator: " · ")
        )
    }

    static func deterministicUUID(_ seed: String) -> UUID {
        var bytes: [UInt8] = []
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in seed.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        for round in 0..<2 {
            var value = hash &+ UInt64(round) &* 0x9e37_79b9_7f4a_7c15
            for _ in 0..<8 {
                bytes.append(UInt8(value & 0xff))
                value >>= 8
            }
        }
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    private func normalizedNumber(_ number: String) -> String {
        let numerator = String(number.split(separator: "/").first ?? "").lowercased()
        return Int(numerator).map(String.init) ?? numerator
    }

    private func key(set: String, number: String, language: CardLanguage) -> String {
        "\(set.lowercased())|\(normalizedNumber(number))|\(language.identifier)"
    }
}
