import Foundation

/// One blueprint the user may confirm as the match for a card. Carries
/// only display data from the export; picking one persists the mapping
/// as `userConfirmed`, never as an automatic guess.
public struct CardTraderMappingCandidate: Sendable, Hashable, Identifiable {
    public var id: Int { blueprint.id }
    public let blueprint: CardTraderBlueprint
    public let expansionName: String?

    public init(blueprint: CardTraderBlueprint, expansionName: String?) {
        self.blueprint = blueprint
        self.expansionName = expansionName
    }
}

/// Outcome of resolving a local card to a CardTrader blueprint.
/// Ambiguity is a first-class result: the caller shows the candidates
/// and stores nothing until the user picks one.
public enum CardTraderMappingResolution: Sendable, Hashable {
    /// Unique name+number match inside a set-matched expansion (or a
    /// unique name match when the export carries no collector numbers
    /// at all for that expansion, declared via `usedCollectorNumber`).
    case automatic(blueprintID: Int, usedCollectorNumber: Bool)
    /// A unique, non-conflicting cross-market printing ID, independent of names.
    case automaticByExactProductID(blueprintID: Int)
    case ambiguous(candidates: [CardTraderMappingCandidate])
    case notFound
}

/// Resolve an exact printing inside a Pokémon expansion, preferring provider
/// identifiers to display names. Translated aliases only come from the same
/// canonical TCGdex printing; conflicting IDs or sibling finishes are never
/// silently mapped by a coincidentally identical name and number.
public struct MatchCardTraderBlueprintUseCase: Sendable {
    public init() {}

    private static let pokemonGameID = 5 // CardTrader API game identifier.

    /// Expansions that could be the card's set, best first, capped so
    /// the caller fetches at most a few blueprint exports.
    public func candidateExpansions(
        for reference: CardTraderCardReference,
        expansions: [CardTraderExpansion],
        evidence: CardTraderMappingEvidence? = nil
    ) -> [CardTraderExpansion] {
        let wanted = wantedSetIdentities(reference, evidence: evidence)
        guard !wanted.isEmpty else { return [] }
        let scored = expansions.compactMap { expansion -> (CardTraderExpansion, Int)? in
            guard expansion.id > 0, expansion.gameID == nil || expansion.gameID == Self.pokemonGameID else { return nil }
            let code = expansion.code.map(Self.normalize) ?? ""
            let name = Self.normalize(expansion.name)
            if wanted.contains(code), !code.isEmpty { return (expansion, 3) }
            if wanted.contains(name) { return (expansion, 2) }
            if wanted.contains(where: { name.contains($0) || $0.contains(name) }),
               name.count >= 4 {
                return (expansion, 1)
            }
            return nil
        }
        let ordered = scored.sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            if lhs.0.name != rhs.0.name { return lhs.0.name < rhs.0.name }
            return lhs.0.id < rhs.0.id
        }
        var seen = Set<Int>()
        return ordered.filter { seen.insert($0.0.id).inserted }.prefix(3).map(\.0)
    }

    public func execute(
        reference: CardTraderCardReference,
        expansions: [CardTraderExpansion],
        blueprints: [CardTraderBlueprint],
        evidence inputEvidence: CardTraderMappingEvidence? = nil
    ) -> CardTraderMappingResolution {
        let evidence = inputEvidence.flatMap { $0.matches(reference) ? $0 : nil }
        let validExpansions = candidateExpansions(for: reference, expansions: expansions, evidence: evidence)
        let expansionIDs = Set(validExpansions.map(\.id))
        let grouped = Dictionary(grouping: blueprints.filter { $0.id > 0 && expansionIDs.contains($0.expansionID) }, by: \.id)
        // Repeated export rows of the same identity are not ambiguity. A
        // conflicting record with the same blueprint ID is not trustworthy.
        let inScope = grouped.values.compactMap { values -> CardTraderBlueprint? in
            Set(values).count == 1 ? values.first : nil
        }
        let wantedNumber = Self.normalizeCollectorNumber(reference.collectorNumber)
        let exactNumber: (CardTraderBlueprint) -> Bool = { blueprint in
            !wantedNumber.isEmpty && blueprint.collectorNumber.map(Self.normalizeCollectorNumber) == wantedNumber
        }
        if let evidence {
            let idMatches = inScope.filter { matchesProductIDs($0, evidence: evidence) }
            let nonConflicting = idMatches.filter { blueprint in
                !conflictsWithProductIDs(blueprint, evidence: evidence)
                    && (blueprint.collectorNumber == nil || exactNumber(blueprint))
            }
            if !idMatches.isEmpty {
                if idMatches.count == 1, nonConflicting.count == 1, let winner = nonConflicting.first {
                    return .automaticByExactProductID(blueprintID: winner.id)
                }
                return nonConflicting.isEmpty ? .notFound : .ambiguous(candidates: candidates(nonConflicting, expansions: validExpansions))
            }
        }

        let names = Set([reference.name, evidence?.canonicalName].compactMap { $0 }.map(Self.normalize).filter { !$0.isEmpty })
        let nameMatches = inScope.filter { blueprint in
            names.contains(Self.normalize(blueprint.name))
                && (evidence.map { !conflictsWithProductIDs(blueprint, evidence: $0) } ?? true)
        }
        guard !nameMatches.isEmpty else { return .notFound }
        let wantedSets = wantedSetIdentities(reference, evidence: evidence)
        let strongExpansionIDs = Set(validExpansions.filter {
            wantedSets.contains(Self.normalize($0.name)) || ($0.code.map { wantedSets.contains(Self.normalize($0)) } ?? false)
        }.map(\.id))
        // A special sibling must have an exact marketplace ID or be
        // explicitly confirmed. A translated alias cannot distinguish foils.
        let isCanonical = reference.sourceProvider == .tcgDex
        let permitsAutomatic = !isCanonical || (
            reference.variantID == reference.tcgDexBaseVariantID
                && (evidence?.permitsNameNumberAutomatic ?? false)
        )
        let exact = nameMatches.filter(exactNumber)
        if exact.count == 1, let only = exact.first, permitsAutomatic, strongExpansionIDs.contains(only.expansionID) {
            return .automatic(blueprintID: only.id, usedCollectorNumber: true)
        }
        if !exact.isEmpty { return .ambiguous(candidates: candidates(exact, expansions: validExpansions)) }
        if nameMatches.allSatisfy({ $0.collectorNumber == nil }), nameMatches.count == 1,
           let only = nameMatches.first, !isCanonical, strongExpansionIDs.contains(only.expansionID) {
            return .automatic(blueprintID: only.id, usedCollectorNumber: false)
        }
        // Name matches with a different/missing collector number are not
        // silently accepted for the current TCGdex printing.
        return .ambiguous(candidates: candidates(nameMatches, expansions: validExpansions))
    }

    private func wantedSetIdentities(_ reference: CardTraderCardReference, evidence: CardTraderMappingEvidence?) -> Set<String> {
        let canonicalSetName = evidence.flatMap { $0.matches(reference) ? $0.canonicalSetName : nil }
        return Set([reference.setCode, reference.setAbbreviation, reference.setName, canonicalSetName]
            .compactMap { $0 }.map(Self.normalize).filter { !$0.isEmpty })
    }

    private func matchesProductIDs(_ blueprint: CardTraderBlueprint, evidence: CardTraderMappingEvidence) -> Bool {
        (evidence.cardmarketID.map { blueprint.cardmarketIDs?.contains($0) == true } ?? false)
            || (evidence.tcgPlayerID.map { blueprint.tcgPlayerID == $0 } ?? false)
    }

    private func conflictsWithProductIDs(_ blueprint: CardTraderBlueprint, evidence: CardTraderMappingEvidence) -> Bool {
        let cmConflict = evidence.cardmarketID.map { id in
            blueprint.cardmarketIDs.map { !$0.isEmpty && !$0.contains(id) } ?? false
        } ?? false
        let tcgConflict = evidence.tcgPlayerID.map { id in
            blueprint.tcgPlayerID.map { $0 != id } ?? false
        } ?? false
        return cmConflict || tcgConflict
    }

    private func candidates(
        _ blueprints: [CardTraderBlueprint],
        expansions: [CardTraderExpansion]
    ) -> [CardTraderMappingCandidate] {
        let namesByID = Dictionary(
            expansions.map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )
        return blueprints
            .sorted { lhs, rhs in
                let left = lhs.collectorNumber ?? ""
                let right = rhs.collectorNumber ?? ""
                if left != right { return left < right }
                return lhs.id < rhs.id
            }
            .prefix(12)
            .map {
                CardTraderMappingCandidate(
                    blueprint: $0, expansionName: namesByID[$0.expansionID]
                )
            }
    }

    /// Folds case, diacritics, and punctuation so "Pokémon" / "Pokemon"
    /// and "Mr. Mime" / "Mr Mime" compare equal, while distinct names
    /// stay distinct.
    public static func normalize(_ value: String) -> String {
        let folded = value.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: Locale(identifier: "en_US")
        )
        let scalars = folded.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) ? Character(scalar) : " "
        }
        return String(scalars)
            .split(separator: " ")
            .joined(separator: " ")
    }

    /// "015/198" -> "15", "TG05" -> "tg5", " 42 " -> "42": numerator
    /// only, leading zeros dropped, letters kept (secret rares differ).
    public static func normalizeCollectorNumber(_ value: String) -> String {
        let numerator = value.split(separator: "/").first.map(String.init) ?? value
        let cleaned = numerator.lowercased().filter { $0.isLetter || $0.isNumber }
        let prefix = cleaned.prefix(while: \.isLetter)
        let number = cleaned.dropFirst(prefix.count)
        guard !number.isEmpty else { return cleaned }
        let significant = number.drop(while: { $0 == "0" })
        return String(prefix) + (significant.isEmpty ? "0" : String(significant))
    }
}
