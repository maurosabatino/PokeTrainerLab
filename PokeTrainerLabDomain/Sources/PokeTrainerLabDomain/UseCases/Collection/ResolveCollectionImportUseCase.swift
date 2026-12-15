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
        default: nil
        }
    }

    public func setCode(for row: CollectionImportRow) -> String? {
        guard let split = row.cardID.lastIndex(of: "-") else { return nil }
        let set = String(row.cardID[..<split]).lowercased()
        let number = String(row.cardID[row.cardID.index(after: split)...])
        guard !set.isEmpty, normalizedNumber(number) == normalizedNumber(row.number) else { return nil }
        return set
    }

    public func execute(
        _ parsed: ParsedCollectionImport, cards: [PokemonCard], internationalLanguage: CardLanguage
    ) -> CollectionImportPlan {
        let index = Dictionary(grouping: cards) { card in
            key(set: card.setCode, number: card.collectorNumber.numerator, language: card.language)
        }
        var resolved: [String: PokemonCard] = [:]
        var quantities: [String: Int] = [:]
        var issues = parsed.issues
        for row in parsed.rows {
            guard let language = language(for: row.locale, internationalLanguage: internationalLanguage) else {
                issues.append(.init(line: row.line, name: row.name, reason: .unsupportedLanguage))
                continue
            }
            guard let set = setCode(for: row),
                  let matches = index[key(set: set, number: row.number, language: language)],
                  let base = matches.first(where: { $0.foil == nil && $0.sourceMetadata.provider == .tcgDex })
            else {
                issues.append(.init(line: row.line, name: row.name, reason: .cardNotFound))
                continue
            }
            let card = variant(of: base, named: row.variant)
            resolved[card.id] = card
            quantities[card.id, default: 0] += row.quantity
        }
        return CollectionImportPlan(
            cards: resolved.values.sorted { $0.id < $1.id },
            ownerships: quantities.map { CardOwnership(variantID: $0.key, copiesCount: $0.value) }.sorted { $0.id < $1.id },
            issues: issues.sorted { $0.line < $1.line }, skippedRows: parsed.skippedRows
        )
    }

    private func normalizedNumber(_ number: String) -> String {
        let numerator = String(number.split(separator: "/").first ?? "").lowercased()
        return Int(numerator).map(String.init) ?? numerator
    }

    private func key(set: String, number: String, language: CardLanguage) -> String {
        "\(set.lowercased())|\(normalizedNumber(number))|\(language.identifier)"
    }

    private func variant(of base: PokemonCard, named name: String) -> PokemonCard {
        if name.lowercased() == "normal" {
            return base
        }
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
}
