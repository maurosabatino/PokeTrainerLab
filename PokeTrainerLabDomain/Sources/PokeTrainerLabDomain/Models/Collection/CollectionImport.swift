import Foundation

/// One owned row from a Dex collection export. The extra Dex columns
/// are kept (category/set/price/notes) so the preview can declare
/// exactly what will and will not be imported; `priceEUR` is the
/// value Dex exported, not a claim about what was paid.
public struct CollectionImportRow: Sendable, Hashable, Identifiable {
    public let line: Int
    public let cardID: String
    public let number: String
    public let name: String
    public let locale: String
    public let variant: String
    public let quantity: Int
    public let category: String
    public let series: String
    public let setName: String
    public let rarity: String
    public let priceEUR: Double?
    public let notes: [String]
    public var id: Int { line }

    public init(
        line: Int, cardID: String, number: String, name: String, locale: String,
        variant: String, quantity: Int, category: String = "", series: String = "",
        setName: String = "", rarity: String = "", priceEUR: Double? = nil,
        notes: [String] = []
    ) {
        self.line = line
        self.cardID = cardID
        self.number = number
        self.name = name
        self.locale = locale
        self.variant = variant
        self.quantity = quantity
        self.category = category
        self.series = series
        self.setName = setName
        self.rarity = rarity
        self.priceEUR = priceEUR
        self.notes = notes
    }
}

public struct CollectionImportIssue: Sendable, Hashable, Identifiable {
    public enum Reason: String, Sendable {
        case invalidRow, unsupportedLanguage, cardNotFound, variantNotFound
    }
    public let line: Int
    public let name: String
    public let reason: Reason
    /// Source identity (Dex id, set, variant) so an unresolved row
    /// can be found in Dex again.
    public let detail: String
    public var id: Int { line }

    public init(line: Int, name: String, reason: Reason, detail: String = "") {
        self.line = line
        self.name = name
        self.reason = reason
        self.detail = detail
    }
}

public struct ParsedCollectionImport: Sendable {
    public let rows: [CollectionImportRow]
    public let issues: [CollectionImportIssue]
    /// Blank rows only. Zero-quantity and non-collection rows are
    /// counted separately so the preview can declare them.
    public let skippedRows: Int
    public let totalRows: Int
    public let zeroQuantityRows: Int
    /// Rows from other Dex lists (e.g. Type `standard`, category
    /// "Da comprare"): never imported as ownership.
    public let nonCollectionRows: Int

    public init(
        rows: [CollectionImportRow], issues: [CollectionImportIssue], skippedRows: Int,
        totalRows: Int? = nil, zeroQuantityRows: Int = 0, nonCollectionRows: Int = 0
    ) {
        self.rows = rows
        self.issues = issues
        self.skippedRows = skippedRows
        self.totalRows = totalRows ?? rows.count + issues.count + skippedRows
        self.zeroQuantityRows = zeroQuantityRows
        self.nonCollectionRows = nonCollectionRows
    }
}

public struct CollectionImportPlan: Sendable {
    public let cards: [PokemonCard]
    public let ownerships: [CardOwnership]
    public let issues: [CollectionImportIssue]
    public let skippedRows: Int
    public let totalRows: Int
    public let zeroQuantityRows: Int
    public let nonCollectionRows: Int
    /// Opening-balance ledger templates (deterministic ids). The
    /// repository records only the quantity delta it actually adds,
    /// so re-importing the same file adds neither copies nor entries.
    public let ledgerEntries: [LedgerEntry]
    /// Printings created locally because TCGDex has no row for that
    /// Dex finish (stamps/promos); declared in the preview.
    public let syntheticVariantIDs: [String]
    public var copiesCount: Int {
        ownerships.reduce(0) { $0 + $1.copiesCount }
    }
    public var ledgerValueEUR: Double {
        ledgerEntries.reduce(0) { $0 + ($1.totalPrice ?? 0) }
    }

    public init(
        cards: [PokemonCard], ownerships: [CardOwnership],
        issues: [CollectionImportIssue], skippedRows: Int,
        totalRows: Int? = nil, zeroQuantityRows: Int = 0,
        nonCollectionRows: Int = 0, ledgerEntries: [LedgerEntry] = [],
        syntheticVariantIDs: [String] = []
    ) {
        self.cards = cards
        self.ownerships = ownerships
        self.issues = issues
        self.skippedRows = skippedRows
        self.totalRows = totalRows ?? ownerships.count + issues.count + skippedRows
        self.zeroQuantityRows = zeroQuantityRows
        self.nonCollectionRows = nonCollectionRows
        self.ledgerEntries = ledgerEntries
        self.syntheticVariantIDs = syntheticVariantIDs
    }
}

public protocol CollectionImportRepository: Sendable {
    func prepare(_ parsed: ParsedCollectionImport, internationalLanguage: CardLanguage) async throws -> CollectionImportPlan
    /// Atomic, idempotent merge: keep the greater of existing and imported counts.
    func apply(_ plan: CollectionImportPlan) async throws
}

public enum CollectionImportError: Error { case invalidCSV, invalidHeaders, fileTooLarge, invalidEncoding }
