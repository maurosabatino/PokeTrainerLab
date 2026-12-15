import Foundation

public struct CollectionImportRow: Sendable, Hashable, Identifiable {
    public let line: Int
    public let cardID: String
    public let number: String
    public let name: String
    public let locale: String
    public let variant: String
    public let quantity: Int
    public var id: Int {
        line
    }

    public init(line: Int, cardID: String, number: String, name: String, locale: String, variant: String, quantity: Int) {
        self.line = line
        self.cardID = cardID
        self.number = number
        self.name = name
        self.locale = locale
        self.variant = variant
        self.quantity = quantity
    }
}

public struct CollectionImportIssue: Sendable, Hashable, Identifiable {
    public enum Reason: String, Sendable { case invalidRow, unsupportedLanguage, cardNotFound }
    public let line: Int
    public let name: String
    public let reason: Reason
    public var id: Int {
        line
    }

    public init(line: Int, name: String, reason: Reason) {
        self.line = line
        self.name = name
        self.reason = reason
    }
}

public struct ParsedCollectionImport: Sendable {
    public let rows: [CollectionImportRow]
    public let issues: [CollectionImportIssue]
    public let skippedRows: Int

    public init(rows: [CollectionImportRow], issues: [CollectionImportIssue], skippedRows: Int) {
        self.rows = rows
        self.issues = issues
        self.skippedRows = skippedRows
    }
}

public struct CollectionImportPlan: Sendable {
    public let cards: [PokemonCard]
    public let ownerships: [CardOwnership]
    public let issues: [CollectionImportIssue]
    public let skippedRows: Int
    public var copiesCount: Int {
        ownerships.reduce(0) { $0 + $1.copiesCount }
    }

    public init(cards: [PokemonCard], ownerships: [CardOwnership], issues: [CollectionImportIssue], skippedRows: Int) {
        self.cards = cards
        self.ownerships = ownerships
        self.issues = issues
        self.skippedRows = skippedRows
    }
}

public protocol CollectionImportRepository: Sendable {
    func prepare(_ parsed: ParsedCollectionImport, internationalLanguage: CardLanguage) async throws -> CollectionImportPlan
    /// Atomic, idempotent merge: keep the greater of existing and imported counts.
    func apply(_ plan: CollectionImportPlan) async throws
}

public enum CollectionImportError: Error { case invalidCSV, invalidHeaders, fileTooLarge, invalidEncoding }
