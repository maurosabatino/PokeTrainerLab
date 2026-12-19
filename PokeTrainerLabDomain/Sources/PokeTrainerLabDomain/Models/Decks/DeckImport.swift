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
}

public struct DeckImportResult: Sendable, Hashable, Codable {
    public let lines: [DeckImportLine]
    public let ignoredLines: [String]

    public init(lines: [DeckImportLine], ignoredLines: [String]) {
        self.lines = lines
        self.ignoredLines = ignoredLines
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
    /// The set abbreviation is not present in the local catalog.
    case setNotInCatalog(line: DeckImportLine)
    /// The set is known but no card with the given collector number was found.
    case cardNotFound(line: DeckImportLine)
    /// Card resolved by (setAbbr, collectorNumber) but the imported name didn't
    /// match the resolved card's name in the user's language. Soft warning.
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
