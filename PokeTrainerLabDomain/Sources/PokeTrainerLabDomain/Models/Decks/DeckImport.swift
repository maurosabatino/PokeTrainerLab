import Foundation

public struct DeckImportLine: Sendable, Hashable, Codable {
    public let quantity: Int
    public let name: String
    public let setCode: String
    public let collectorNumber: String
    public let section: DeckSection

    public init(quantity: Int, name: String, setCode: String, collectorNumber: String, section: DeckSection) {
        self.quantity = quantity
        self.name = name
        self.setCode = setCode
        self.collectorNumber = collectorNumber
        self.section = section
    }

    /// False for name-only lines (e.g. a special Energy without
    /// set/number): kept and declared, never silently dropped.
    public var hasPrintingReference: Bool {
        !setCode.isEmpty && !collectorNumber.isEmpty
    }

    /// Merges duplicate printings (folded name + set + normalised
    /// collector number), first-seen order, chunking quantities at 60
    /// so each line keeps the `1...60` parser invariant.
    public static func mergingDuplicates(_ lines: [DeckImportLine]) -> [DeckImportLine] {
        var order: [String] = []
        var grouped: [String: DeckImportLine] = [:]
        var quantities: [String: Int] = [:]
        for line in lines where line.quantity > 0 {
            let key = [
                line.name.normalizedForSearch,
                line.setCode.uppercased(),
                DeckImportReferenceNormalizer.normalizedCollectorNumber(line.collectorNumber)
            ].joined(separator: "\u{1F}")
            if let existing = grouped[key] {
                if existing.section == .unknown, line.section != .unknown {
                    grouped[key] = DeckImportLine(
                        quantity: existing.quantity, name: existing.name,
                        setCode: existing.setCode,
                        collectorNumber: existing.collectorNumber, section: line.section
                    )
                }
            } else {
                order.append(key)
                grouped[key] = line
                quantities[key] = 0
            }
            quantities[key] = (quantities[key] ?? 0).saturatedAdding(max(line.quantity, 0))
        }
        return order.flatMap { key -> [DeckImportLine] in
            guard let line = grouped[key] else { return [] }
            var remaining = quantities[key] ?? line.quantity
            var chunks: [DeckImportLine] = []
            while remaining > 60 {
                chunks.append(DeckImportLine(
                    quantity: 60, name: line.name, setCode: line.setCode,
                    collectorNumber: line.collectorNumber, section: line.section
                ))
                remaining -= 60
            }
            if remaining > 0 {
                chunks.append(DeckImportLine(
                    quantity: remaining, name: line.name, setCode: line.setCode,
                    collectorNumber: line.collectorNumber, section: line.section
                ))
            }
            return chunks
        }
    }
}

/// Shared normalisation for parsing, merging and resolution:
/// `001`, `1`, `001/198`, `#001` are one numerator; `TG01` == `TG1`.
public enum DeckImportReferenceNormalizer {
    public static func numerator(of collectorNumber: String) -> String {
        var value = collectorNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        if let slash = value.firstIndex(of: "/") {
            value = String(value[..<slash])
        }
        return value.trimmingCharacters(in: .whitespaces).uppercased()
    }

    public static func normalizedCollectorNumber(_ collectorNumber: String) -> String {
        let value = numerator(of: collectorNumber)
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
        let letters = value.prefix { $0.isLetter }
        let rest = value.dropFirst(letters.count)
        let digits = rest.prefix { $0.isNumber }
        let suffix = rest.dropFirst(digits.count)
        guard !digits.isEmpty else { return value }
        let trimmed = digits.drop { $0 == "0" }
        return String(letters) + (trimmed.isEmpty ? "0" : String(trimmed)) + String(suffix)
    }
}

/// Non-fatal import diagnostics: declared header/footer counts that
/// disagree with the parsed cards, and capped input, are surfaced.
public enum DeckImportWarning: Sendable, Hashable, Codable {
    case sectionCountMismatch(section: DeckSection, declared: Int, actual: Int)
    case totalCountMismatch(declared: Int, actual: Int)
    case inputTruncated
}

public struct DeckImportResult: Sendable, Hashable, Codable {
    public let lines: [DeckImportLine]
    public let ignoredLines: [String]
    public let warnings: [DeckImportWarning]

    public init(lines: [DeckImportLine], ignoredLines: [String], warnings: [DeckImportWarning] = []) {
        self.lines = lines
        self.ignoredLines = ignoredLines
        self.warnings = warnings
    }

    public var unknownLines: [DeckImportLine] {
        lines.filter { $0.section == .unknown }
    }

    public var totalCards: Int {
        Int.saturatedSum(lines.map(\.quantity))
    }

    private enum CodingKeys: String, CodingKey {
        case lines, ignoredLines, warnings
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lines = try container.decode([DeckImportLine].self, forKey: .lines)
        ignoredLines = try container.decode([String].self, forKey: .ignoredLines)
        warnings = try container.decodeIfPresent([DeckImportWarning].self, forKey: .warnings) ?? []
    }
}

public struct DeckResolvedImportLine: Sendable, Hashable, Codable {
    public let importLine: DeckImportLine
    public let card: PokemonCard

    public init(importLine: DeckImportLine, card: PokemonCard) {
        self.importLine = importLine
        self.card = card
    }
}

public enum DeckImportResolutionIssue: Sendable, Hashable, Codable {
    case setNotInCatalog(line: DeckImportLine)
    case cardNotFound(line: DeckImportLine)
    case nameMismatch(line: DeckImportLine, resolvedCardName: String)

    public var isNameMismatch: Bool {
        if case .nameMismatch = self { return true }
        return false
    }
}

public struct DeckImportResolutionResult: Sendable, Hashable, Codable {
    public let resolvedLines: [DeckResolvedImportLine]
    public let issues: [DeckImportResolutionIssue]

    public init(resolvedLines: [DeckResolvedImportLine], issues: [DeckImportResolutionIssue]) {
        self.resolvedLines = resolvedLines
        self.issues = issues
    }
}
