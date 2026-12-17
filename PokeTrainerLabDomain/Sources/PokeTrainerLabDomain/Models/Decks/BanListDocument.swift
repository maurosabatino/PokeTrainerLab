import Foundation

/// Ban lists for both competitive formats, as imported by the user.
///
/// There is no stable machine-readable ban-list source to fetch: the
/// official list on pokemon.com is an HTML page (no API), the Limitless
/// API covers tournaments/decklists (no ban endpoint), and TCGDex
/// `legal` flags are set-level and do not encode individual bans. So the
/// app ships no bans of its own and instead accepts a validated JSON
/// document the user supplies (schema in `Docs/architecture/ban-list.md`).
/// Until one is imported both lists are empty and legality stays
/// regulation-mark/era based.
public struct FormatBanLists: Sendable, Hashable, Codable {
    public let standard: FormatBanList
    public let expanded: FormatBanList

    public init(standard: FormatBanList = .empty, expanded: FormatBanList = .empty) {
        self.standard = standard
        self.expanded = expanded
    }

    public static let empty = FormatBanLists()

    public func banList(for format: DeckFormat) -> FormatBanList {
        switch format {
        case .standard:
            return standard
        case .expanded:
            return expanded
        case .unlimited:
            return .empty
        }
    }
}

/// One user-supplied ban-list document (schema version 1). Entries match
/// by `deckLimitID` when present, otherwise by normalised card name plus
/// optional set abbreviation — see `FormatBanList.contains(card:)`.
public struct BanListDocument: Sendable, Hashable, Codable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    /// Free-text provenance the user declares (e.g. the official page the
    /// list was transcribed from). Displayed, never trusted as verified.
    public let source: String?
    /// `yyyy-MM-dd` date the list is stated to be current as of.
    public let updatedAt: String?
    public let standard: [FormatBanList.Entry]
    public let expanded: [FormatBanList.Entry]

    public init(
        schemaVersion: Int = BanListDocument.currentSchemaVersion,
        source: String? = nil,
        updatedAt: String? = nil,
        standard: [FormatBanList.Entry] = [],
        expanded: [FormatBanList.Entry] = []
    ) {
        self.schemaVersion = schemaVersion
        self.source = source
        self.updatedAt = updatedAt
        self.standard = standard
        self.expanded = expanded
    }

    public var banLists: FormatBanLists {
        FormatBanLists(
            standard: FormatBanList(entries: standard),
            expanded: FormatBanList(entries: expanded)
        )
    }

    public var totalEntryCount: Int {
        standard.count + expanded.count
    }
}

/// A ban-list document as persisted on device, with when it was imported.
public struct StoredBanList: Sendable, Hashable, Codable {
    public let document: BanListDocument
    public let importedAt: Date

    public init(document: BanListDocument, importedAt: Date) {
        self.document = document
        self.importedAt = importedAt
    }
}
