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
    case ambiguous(candidates: [CardTraderMappingCandidate])
    case notFound
}

/// Prudent TCGDex -> CardTrader blueprint matching.
///
/// Rules, in order:
/// 1. Expansions are shortlisted by normalized set code, abbreviation,
///    or set name. No shortlist means `notFound`: the whole catalog is
///    never scanned and no mapping is invented.
/// 2. Inside the shortlisted expansions' blueprints, the normalized
///    card name must match exactly (diacritics/punctuation folded).
/// 3. When blueprints carry collector numbers, the normalized number
///    must also match; a unique survivor is automatic, several are
///    ambiguous (foil/version variants are the usual cause).
/// 4. When no blueprint in the expansion carries a number, a unique
///    name match is automatic but flagged, several are ambiguous.
public struct MatchCardTraderBlueprintUseCase: Sendable {
    public init() {}

    /// Expansions that could be the card's set, best first, capped so
    /// the caller fetches at most a few blueprint exports.
    public func candidateExpansions(
        for reference: CardTraderCardReference,
        expansions: [CardTraderExpansion]
    ) -> [CardTraderExpansion] {
        let wanted = [reference.setCode, reference.setAbbreviation, reference.setName]
            .compactMap { $0 }
            .map(Self.normalize)
            .filter { !$0.isEmpty }
        guard !wanted.isEmpty else { return [] }
        let scored = expansions.compactMap { expansion -> (CardTraderExpansion, Int)? in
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
        return scored
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                return lhs.0.name < rhs.0.name
            }
            .prefix(3)
            .map(\.0)
    }

    public func execute(
        reference: CardTraderCardReference,
        expansions: [CardTraderExpansion],
        blueprints: [CardTraderBlueprint]
    ) -> CardTraderMappingResolution {
        let expansionIDs = Set(expansions.map(\.id))
        let inScope = blueprints.filter { expansionIDs.contains($0.expansionID) }
        let wantedName = Self.normalize(reference.name)
        let nameMatches = inScope.filter { Self.normalize($0.name) == wantedName }
        guard !nameMatches.isEmpty else { return .notFound }

        let wantedNumber = Self.normalizeCollectorNumber(reference.collectorNumber)
        let numbered = nameMatches.filter { $0.collectorNumber != nil }
        if !numbered.isEmpty, !wantedNumber.isEmpty {
            let exact = numbered.filter {
                Self.normalizeCollectorNumber($0.collectorNumber ?? "") == wantedNumber
            }
            if exact.count == 1, let only = exact.first {
                return .automatic(blueprintID: only.id, usedCollectorNumber: true)
            }
            if exact.count > 1 {
                return .ambiguous(candidates: candidates(exact, expansions: expansions))
            }
            // Name matches exist but none with this number: showing
            // them for confirmation beats guessing a different printing.
            return .ambiguous(candidates: candidates(nameMatches, expansions: expansions))
        }

        if nameMatches.count == 1, let only = nameMatches.first {
            return .automatic(blueprintID: only.id, usedCollectorNumber: false)
        }
        return .ambiguous(candidates: candidates(nameMatches, expansions: expansions))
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
