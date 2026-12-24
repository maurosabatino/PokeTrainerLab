import Foundation

/// Resolves parsed import lines against the local catalog. Per-line
/// failures become `DeckImportResolutionIssue`s rather than thrown
/// errors so the user can review and correct them.
///
/// Lookup is normalised, not exact-string: leading zeros (`001` vs
/// `1`), `/total` suffixes, `#` prefixes, letter-prefixed numbers
/// (`TG01` vs `TG1`) and the common promo set aliases (`PR-SV` vs
/// `SVP`, `PR-SW` vs `SWSH`, …) all try the equivalent references
/// before a line is declared unresolved. A name-only Energy line
/// resolves only when exactly one catalog printing carries that exact
/// name; ambiguity stays unresolved instead of guessing a printing.
public struct ResolveDeckImportLinesUseCase: Sendable {
    public init() {}

    public func execute(
        lines: [DeckImportLine],
        repository: CardRepository,
        language: CardLanguage
    ) async throws -> DeckImportResolutionResult {
        let language = language.isInternationalDeckLanguage ? language : .english
        var resolvedLines: [DeckResolvedImportLine] = []
        var issues: [DeckImportResolutionIssue] = []

        for line in lines {
            let outcome = try await resolve(line, repository: repository, language: language)
            switch outcome {
            case let .resolved(card):
                resolvedLines.append(DeckResolvedImportLine(importLine: line, card: card))
                if !namesMatch(importedName: line.name, resolvedName: card.name) {
                    issues.append(.nameMismatch(line: line, resolvedCardName: card.name))
                }
            case let .issue(issue):
                issues.append(issue)
            }
        }
        return DeckImportResolutionResult(resolvedLines: resolvedLines, issues: issues)
    }

    private enum Outcome {
        case resolved(PokemonCard)
        case issue(DeckImportResolutionIssue)
    }

    private func resolve(
        _ line: DeckImportLine, repository: CardRepository, language: CardLanguage
    ) async throws -> Outcome {
        guard line.hasPrintingReference else {
            if let card = try await uniqueEnergyPrinting(named: line.name, repository: repository, language: language) {
                return .resolved(card)
            }
            return .issue(.cardNotFound(line: line))
        }

        var sawKnownSet = false
        for reference in Self.candidateReferences(for: line) {
            do {
                let candidates = try await repository.cards(
                    setAbbreviation: reference.setCode,
                    collectorNumber: reference.collectorNumber,
                    language: language
                )
                sawKnownSet = true
                // Guard against a fuzzy repository: only accept cards
                // whose numerator normalises to the requested one.
                let matching = candidates.filter(\.language.isInternationalDeckLanguage).filter {
                    DeckImportReferenceNormalizer.normalizedCollectorNumber($0.collectorNumber.numerator)
                        == DeckImportReferenceNormalizer.normalizedCollectorNumber(reference.collectorNumber)
                        || DeckImportReferenceNormalizer.normalizedCollectorNumber(
                            $0.setAbbreviation + $0.collectorNumber.numerator
                        ) == DeckImportReferenceNormalizer.normalizedCollectorNumber(reference.collectorNumber)
                }
                if let card = matching.first(where: { $0.foil == nil }) ?? matching.first {
                    return .resolved(card)
                }
            } catch CardRepositoryError.setNotInCatalog {
                continue
            }
        }
        return .issue(sawKnownSet ? .cardNotFound(line: line) : .setNotInCatalog(line: line))
    }

    private func uniqueEnergyPrinting(
        named name: String, repository: CardRepository, language: CardLanguage
    ) async throws -> PokemonCard? {
        let candidates = try await repository.cards(matchingName: name, language: language)
        let exact = candidates.filter {
            $0.language.isInternationalDeckLanguage && $0.cardType == .energy && $0.name.normalizedForSearch == name.normalizedForSearch
        }
        let printings = Dictionary(grouping: exact, by: \.id)
        guard printings.count == 1, let only = exact.first else { return nil }
        return exact.first(where: { $0.foil == nil }) ?? only
    }

    private func namesMatch(importedName: String, resolvedName: String) -> Bool {
        importedName.normalizedForSearch == resolvedName.normalizedForSearch
    }

    // MARK: - Candidate references

    struct Reference: Hashable {
        let setCode: String
        let collectorNumber: String
    }

    /// Promo set spellings seen across PTCGL / Limitless / printed
    /// cards, mapped to every equivalent worth trying.
    private static let setAliases: [String: [String]] = [
        "PR-SV": ["SVP"], "PRSV": ["SVP"], "SV-P": ["SVP"], "SVP": ["PR-SV"],
        "PR-SW": ["SWSH", "SWSHP"], "PRSW": ["SWSH", "SWSHP"],
        "SWSHP": ["SWSH", "PR-SW"], "SWSH": ["PR-SW", "SWSHP"],
        "PR-SM": ["SMP", "SM"], "SMP": ["PR-SM", "SM"],
        "PR-XY": ["XYP", "XY"], "XYP": ["PR-XY", "XY"],
        "PR-BW": ["BWP", "BW"], "BWP": ["PR-BW", "BW"],
        "PR-ME": ["MEP"], "MEP": ["PR-ME"],
        "PR-DP": ["DP"], "PR-HGSS": ["HGSS"]
    ]

    static func candidateReferences(for line: DeckImportLine) -> [Reference] {
        let setCode = line.setCode.uppercased()
        let numerator = DeckImportReferenceNormalizer.numerator(of: line.collectorNumber)
        var setCodes = [setCode]
        setCodes.append(contentsOf: setAliases[setCode] ?? [])
        let hyphenless = setCode.replacingOccurrences(of: "-", with: "")
        if hyphenless != setCode { setCodes.append(hyphenless) }

        var references: [Reference] = []
        var seen: Set<Reference> = []
        func add(_ set: String, _ number: String) {
            let reference = Reference(setCode: set, collectorNumber: number)
            if seen.insert(reference).inserted {
                references.append(reference)
            }
        }
        for set in setCodes {
            for number in numberVariants(numerator, setCode: set) {
                add(set, number)
            }
        }
        return references
    }

    /// `001` -> `001, 01, 1`; `TG1` -> `TG1, TG01, TG001`;
    /// `SVP001` under set `SVP` also tries `001, 1` (prefix stored in
    /// the numerator by some catalogs, split by others), and a bare
    /// number under a promo set also tries the combined form.
    private static func numberVariants(_ numerator: String, setCode: String) -> [String] {
        var bases = [numerator]
        let upper = numerator.uppercased()
        if upper.hasPrefix(setCode), upper.count > setCode.count {
            let stripped = String(upper.dropFirst(setCode.count)).drop { $0 == "-" }
            if !stripped.isEmpty { bases.append(String(stripped)) }
        }
        var variants: [String] = []
        for base in bases {
            variants.append(contentsOf: paddedVariants(base))
            if base.allSatisfy({ $0.isNumber }) {
                variants.append(contentsOf: paddedVariants(setCode + base))
            }
        }
        var seen: Set<String> = []
        return variants.filter { seen.insert($0).inserted }
    }

    private static func paddedVariants(_ value: String) -> [String] {
        let letters = value.prefix { $0.isLetter }
        let rest = value.dropFirst(letters.count)
        let digits = rest.prefix { $0.isNumber }
        let suffix = rest.dropFirst(digits.count)
        guard !digits.isEmpty else { return [value] }
        let trimmed = digits.drop { $0 == "0" }
        let core = trimmed.isEmpty ? "0" : String(trimmed)
        var variants = [value]
        for width in [1, 2, 3] where core.count < width {
            let padded = String(repeating: "0", count: width - core.count) + core
            variants.append(String(letters) + padded + String(suffix))
        }
        variants.append(String(letters) + core + String(suffix))
        var seen: Set<String> = []
        return variants.filter { seen.insert($0).inserted }
    }
}
