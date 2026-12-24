import Foundation

/// Parses decklist text into structured `DeckImportLine`s. Pure, IO-free.
///
/// Accepted shapes (PTCGL, Limitless, and common hand-written variants):
/// - Section headers in EN/IT plus basic FR/DE/ES/PT, with or without a
///   declared count (`Pokémon: 12`, `Trainer (28)`, `Energia - 8`,
///   `**Energy**`, `## Pokémon`), and a total footer in those languages.
///   Declared counts that disagree with the parsed cards become
///   `DeckImportWarning`s instead of being trusted or dropped.
/// - Card lines `4 Name SET 128`, `4x Name (SET) 128`,
///   `- 4 Name [SET 128]`, `x4 Name SET #128/167`, tab/NBSP/BOM noise,
///   bullets and markdown emphasis.
/// - Name-only basic Energy in the common forms of those languages
///   (`12 Basic Lightning Energy`, `Energia Lampo`, `Énergie Plante`,
///   `Pflanzenenergie`, `Energía Planta`, `Energia de Planta`), mapped
///   to the canonical SVE printing; other name-only Energy lines are
///   kept as unresolved lines with no printing reference.
/// - Duplicate printings are merged. Anything unrecognised lands in
///   `ignoredLines`; lines before any header keep section `.unknown`.
public struct ParseDeckImportUseCase: Sendable {
    /// Hard input bounds: a pasted/fetched decklist is untrusted input.
    public static let maxTextCharacters = 100_000
    public static let maxLines = 500
    public static let maxLineCharacters = 500
    public static let maxNameCharacters = 120
    public static let maxSetCodeCharacters = 12
    public static let maxCollectorNumberCharacters = 12
    public static let quantityRange = 1...60

    public init() {}

    public func execute(text: String) -> DeckImportResult {
        var warnings: [DeckImportWarning] = []
        if text.count > Self.maxTextCharacters {
            warnings.append(.inputTruncated)
        }
        let normalizedText = Self.normalizingWhitespace(String(text.prefix(Self.maxTextCharacters)))
        var currentSection = DeckSection.unknown
        var parsedLines: [DeckImportLine] = []
        var ignoredLines: [String] = []
        var declaredSectionCounts: [DeckSection: Int] = [:]
        var declaredTotal: Int?
        var processedLines = 0
        var truncated = warnings.contains(.inputTruncated)

        for rawSubstring in normalizedText.split(whereSeparator: \.isNewline) {
            let rawLine = rawSubstring.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawLine.isEmpty else { continue }
            guard processedLines < Self.maxLines else {
                truncated = true
                break
            }
            processedLines += 1
            guard rawLine.count <= Self.maxLineCharacters else {
                ignoredLines.append(String(rawLine.prefix(Self.maxLineCharacters)))
                continue
            }
            let line = Self.strippingDecorations(rawLine)
            if let total = Self.footerTotal(in: line) {
                declaredTotal = total
                continue
            }
            if let header = Self.sectionHeader(in: line) {
                currentSection = header.section
                if let count = header.declaredCount {
                    declaredSectionCounts[header.section] =
                        (declaredSectionCounts[header.section] ?? 0).saturatedAdding(count)
                }
                continue
            }
            guard let parsed = parseCardLine(line, section: currentSection) else {
                ignoredLines.append(rawLine)
                continue
            }
            parsedLines.append(parsed)
        }

        let merged = DeckImportLine.mergingDuplicates(parsedLines)
        for section in [DeckSection.pokemon, .trainer, .energy, .unknown] {
            guard let declared = declaredSectionCounts[section] else { continue }
            let actual = Int.saturatedSum(merged.filter { $0.section == section }.map(\.quantity))
            if declared != actual {
                warnings.append(.sectionCountMismatch(section: section, declared: declared, actual: actual))
            }
        }
        if let declaredTotal {
            let actual = Int.saturatedSum(merged.map(\.quantity))
            if declaredTotal != actual {
                warnings.append(.totalCountMismatch(declared: declaredTotal, actual: actual))
            }
        }
        if truncated, !warnings.contains(.inputTruncated) {
            warnings.append(.inputTruncated)
        }
        return DeckImportResult(lines: merged, ignoredLines: ignoredLines, warnings: warnings)
    }

    // MARK: - Line cleaning

    /// BOM / zero-width characters are removed; tabs and every Unicode
    /// space (NBSP, narrow NBSP, ideographic, …) become plain spaces.
    static func normalizingWhitespace(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0xFEFF, 0x200B, 0x2060:
                continue
            case 0x0009, 0x00A0, 0x1680, 0x2000...0x200A, 0x202F, 0x205F, 0x3000:
                result.append(" ")
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    /// Bullets, markdown heading/emphasis and blockquote markers.
    static func strippingDecorations(_ line: String) -> String {
        var value = line.trimmingCharacters(in: .whitespaces)
        var changed = true
        while changed {
            changed = false
            for prefix in ["- ", "• ", "* ", "– ", "— ", "· ", "▪ ", "◦ ", "+ ", "> ", "# ", "## ", "### "] {
                if value.hasPrefix(prefix) {
                    value = String(value.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                    changed = true
                }
            }
            if value.hasPrefix("**"), value.hasSuffix("**"), value.count > 4 {
                value = String(value.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces)
                changed = true
            }
            if value.hasPrefix("__"), value.hasSuffix("__"), value.count > 4 {
                value = String(value.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces)
                changed = true
            }
        }
        return value
    }

    // MARK: - Headers and footer

    private struct SectionHeader {
        let section: DeckSection
        let declaredCount: Int?
    }

    /// Folded (diacritic-free, lowercase) header labels per section.
    private static let sectionLabels: [String: DeckSection] = {
        var labels: [String: DeckSection] = [:]
        let groups: [(DeckSection, [String])] = [
            (.pokemon, [
                "pokemon", "pokemon cards", "carte pokemon", "cartes pokemon",
                "pokemon karten", "cartas pokemon", "cartas de pokemon"
            ]),
            (.trainer, [
                "trainer", "trainers", "trainer cards",
                "allenatore", "allenatori", "carte allenatore", "carte allenatori",
                "dresseur", "dresseurs", "cartes dresseur", "cartes dresseurs",
                "trainerkarten",
                "entrenador", "entrenadores", "cartas de entrenador", "cartas entrenador",
                "treinador", "treinadores", "cartas de treinador", "cartas treinador"
            ]),
            (.energy, [
                "energy", "energies", "energy cards",
                "energia", "energie", "carte energia", "carte energie",
                "cartes energie", "energiekarten",
                "energias", "cartas de energia", "cartas energia"
            ]),
            (.unknown, [
                "unknown", "unresolved", "unresolved / unknown", "unknown / unresolved",
                "sconosciute", "non risolte", "non risolte / sconosciute",
                "inconnues", "non resolues", "unbekannt", "nicht aufgelost",
                "desconocidas", "no resueltas", "desconhecidas", "nao resolvidas"
            ])
        ]
        for (section, names) in groups {
            for name in names { labels[name] = section }
        }
        return labels
    }()

    private static let footerLabels: Set<String> = [
        "total cards", "total", "totale carte", "totale",
        "total de cartes", "gesamtkarten", "karten gesamt", "gesamt",
        "total de cartas", "total cartas"
    ]

    private static func sectionHeader(in line: String) -> SectionHeader? {
        let (label, count) = labelAndCount(in: line)
        guard let section = sectionLabels[label] else { return nil }
        return SectionHeader(section: section, declaredCount: count)
    }

    private static func footerTotal(in line: String) -> Int? {
        let (label, count) = labelAndCount(in: line)
        guard footerLabels.contains(label), let count else { return nil }
        return count
    }

    /// Splits `Pokémon: 12` / `Trainer (28)` / `Energia - 8` / `Energy`
    /// into a folded label and the optional declared count.
    private static func labelAndCount(in line: String) -> (label: String, count: Int?) {
        var value = line.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("["), value.hasSuffix("]") {
            value = String(value.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        }
        // Trailing count, optionally parenthesised.
        let pattern = #"^(.*?)[\s:=\-–—]*\(?(\d{1,4})\)?\s*$"#
        if let match = firstMatch(pattern, in: value),
           let labelRange = Range(match.range(at: 1), in: value),
           let countRange = Range(match.range(at: 2), in: value),
           let count = Int(value[countRange]) {
            let label = foldedLabel(String(value[labelRange]))
            if !label.isEmpty {
                return (label, count)
            }
        }
        return (foldedLabel(value), nil)
    }

    private static func foldedLabel(_ value: String) -> String {
        value.normalizedForSearch
            .trimmingCharacters(in: CharacterSet(charactersIn: " :.-–—()[]"))
            .split(separator: " ").joined(separator: " ")
    }

    // MARK: - Card lines

    private func parseCardLine(_ line: String, section: DeckSection) -> DeckImportLine? {
        guard let (quantity, rest) = Self.quantityAndRest(in: line),
              Self.quantityRange.contains(quantity)
        else { return nil }

        // `Name (SET 128)` / `Name [SET 128]`
        if let match = Self.firstMatch(
            #"^(.+?)\s*[\(\[]([A-Za-z][A-Za-z0-9\-]{1,11})\s+#?([A-Za-z0-9]+(?:/[A-Za-z0-9]+)?)[\)\]]$"#,
            in: rest
        ), let parsed = lineFromMatch(match, in: rest, quantity: quantity, section: section) {
            return parsed
        }
        // `Name (SET) 128` / `Name [SET] #128`
        if let match = Self.firstMatch(
            #"^(.+?)\s*[\(\[]([A-Za-z][A-Za-z0-9\-]{1,11})[\)\]]\s+#?([A-Za-z0-9]+(?:/[A-Za-z0-9]+)?)$"#,
            in: rest
        ), let parsed = lineFromMatch(match, in: rest, quantity: quantity, section: section) {
            return parsed
        }

        let tokens = rest.split(separator: " ").map(String.init)
        // Standard `Name SET 128` (collector may carry `#` or `/total`).
        if tokens.count >= 3,
           Self.isCollectorToken(tokens[tokens.count - 1]),
           Self.isSetToken(tokens[tokens.count - 2]) {
            let name = tokens[..<(tokens.count - 2)].joined(separator: " ")
            return makeLine(
                quantity: quantity, name: name,
                setCode: tokens[tokens.count - 2],
                collectorNumber: tokens[tokens.count - 1], section: section
            )
        }
        // Combined promo reference: `Name SVP001`, `Name SWSH074`.
        if tokens.count >= 2, let combined = Self.combinedPromoReference(tokens[tokens.count - 1]) {
            let name = tokens[..<(tokens.count - 1)].joined(separator: " ")
            return makeLine(
                quantity: quantity, name: name,
                setCode: combined.setCode, collectorNumber: combined.number, section: section
            )
        }
        // `Name #128` with no set: kept unresolved, not dropped.
        if tokens.count >= 2, tokens[tokens.count - 1].hasPrefix("#"),
           Self.isCollectorToken(tokens[tokens.count - 1]) {
            let name = tokens[..<(tokens.count - 1)].joined(separator: " ")
            return makeLine(
                quantity: quantity, name: name, setCode: "",
                collectorNumber: tokens[tokens.count - 1], section: section
            )
        }
        // Name-only Energy (basic forms map to SVE; the rest stays
        // unresolved with no printing reference).
        if let energy = Self.nameOnlyEnergy(rest, section: section) {
            return makeLine(
                quantity: quantity, name: rest,
                setCode: energy.setCode, collectorNumber: energy.number, section: .energy
            )
        }
        // Single-token name in an unknown/unresolved section: this is
        // how an exported unknown card (`2 ghost-id`) round-trips.
        if section == .unknown, tokens.count == 1 {
            return makeLine(
                quantity: quantity, name: rest, setCode: "", collectorNumber: "", section: .unknown
            )
        }
        return nil
    }

    private func lineFromMatch(
        _ match: NSTextCheckingResult, in rest: String, quantity: Int, section: DeckSection
    ) -> DeckImportLine? {
        guard let nameRange = Range(match.range(at: 1), in: rest),
              let setRange = Range(match.range(at: 2), in: rest),
              let numberRange = Range(match.range(at: 3), in: rest)
        else { return nil }
        return makeLine(
            quantity: quantity, name: String(rest[nameRange]),
            setCode: String(rest[setRange]),
            collectorNumber: String(rest[numberRange]), section: section
        )
    }

    private func makeLine(
        quantity: Int, name: String, setCode: String, collectorNumber: String, section: DeckSection
    ) -> DeckImportLine? {
        let cleanName = name.trimmingCharacters(in: .whitespaces)
        let cleanSet = setCode.trimmingCharacters(in: .whitespaces).uppercased()
        let cleanNumber = DeckImportReferenceNormalizer.numerator(of: collectorNumber)
        guard !cleanName.isEmpty,
              cleanName.count <= Self.maxNameCharacters,
              cleanSet.count <= Self.maxSetCodeCharacters,
              cleanNumber.count <= Self.maxCollectorNumberCharacters
        else { return nil }
        return DeckImportLine(
            quantity: quantity, name: cleanName, setCode: cleanSet,
            collectorNumber: cleanNumber, section: section
        )
    }

    /// `4 Name`, `4x Name`, `4 x Name`, `x4 Name`, `(4) Name`.
    private static func quantityAndRest(in line: String) -> (quantity: Int, rest: String)? {
        let patterns = [
            #"^\(\s*(\d{1,3})\s*\)\s+(.+)$"#,
            #"^[xX×]\s*(\d{1,3})\s+(.+)$"#,
            #"^(\d{1,3})\s*[xX×]?\s+(.+)$"#
        ]
        for pattern in patterns {
            guard let match = firstMatch(pattern, in: line),
                  let quantityRange = Range(match.range(at: 1), in: line),
                  let restRange = Range(match.range(at: 2), in: line),
                  let quantity = Int(line[quantityRange])
            else { continue }
            let rest = String(line[restRange]).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty {
                return (quantity, rest)
            }
        }
        return nil
    }

    private static func isSetToken(_ token: String) -> Bool {
        firstMatch(#"^[A-Za-z][A-Za-z0-9\-]{1,11}$"#, in: token) != nil
    }

    private static func isCollectorToken(_ token: String) -> Bool {
        firstMatch(#"^#?[A-Za-z]{0,6}\d{1,4}[A-Za-z]?(?:/\d{1,4})?$"#, in: token) != nil
    }

    private static let promoPrefixes: Set<String> = [
        "SVP", "SWSH", "MEP", "SMP", "XYP", "BWP", "HGSS", "SM", "XY", "BW", "DP"
    ]

    private static func combinedPromoReference(_ token: String) -> (setCode: String, number: String)? {
        let upper = token.uppercased()
        for prefix in promoPrefixes.sorted(by: { $0.count > $1.count }) {
            guard upper.hasPrefix(prefix) else { continue }
            let digits = upper.dropFirst(prefix.count).drop { $0 == "-" }
            if !digits.isEmpty, digits.allSatisfy({ $0.isNumber }) {
                return (prefix, String(digits))
            }
        }
        return nil
    }

    // MARK: - Name-only Energy

    /// Folded type word -> SVE collector number for basic Energy.
    private static let basicEnergyNumbers: [String: String] = [
        "grass": "1", "erba": "1", "plante": "1", "pflanze": "1", "pflanzen": "1", "planta": "1",
        "fire": "2", "fuoco": "2", "feu": "2", "feuer": "2", "fuego": "2", "fogo": "2",
        "water": "3", "acqua": "3", "eau": "3", "wasser": "3", "agua": "3",
        "lightning": "4", "lampo": "4", "electrique": "4", "blitz": "4",
        "rayo": "4", "electrico": "4", "eletrico": "4", "elettro": "4",
        "psychic": "5", "psico": "5", "psy": "5", "psycho": "5",
        "psiquica": "5", "psiquico": "5",
        "fighting": "6", "lotta": "6", "combat": "6", "kampf": "6", "lucha": "6", "luta": "6",
        "darkness": "7", "oscurita": "7", "obscurite": "7", "finsternis": "7",
        "oscuridad": "7", "escuridao": "7",
        "metal": "8", "metallo": "8", "metall": "8"
    ]

    private static func nameOnlyEnergy(
        _ name: String, section: DeckSection
    ) -> (setCode: String, number: String)? {
        let folded = name.normalizedForSearch
        let stopwords: Set<String> = [
            "basic", "base", "basis", "basica", "basico", "de", "di", "da", "do",
            "energy", "energia", "energie", "energias"
        ]
        var words = folded.split(separator: " ").map(String.init).filter { !stopwords.contains($0) }
        // German compounds: `Pflanzenenergie`, `Feuerenergie`, …
        if words.count == 1, words[0].hasSuffix("energie"), words[0].count > 7 {
            words = [String(words[0].dropLast("energie".count))]
        }
        if words.count == 1, let number = basicEnergyNumbers[words[0]] {
            return ("SVE", number)
        }
        // Any other Energy named without a printing (special Energy,
        // Fairy, …) is kept unresolved instead of being ignored, but
        // only when it really reads as Energy or sits in that section.
        let readsAsEnergy = folded.contains("energy") || folded.contains("energia")
            || folded.contains("energie")
        if readsAsEnergy || section == .energy {
            return ("", "")
        }
        return nil
    }

    // MARK: - Regex helper

    static func firstMatch(_ pattern: String, in value: String) -> NSTextCheckingResult? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        return regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value))
    }
}
