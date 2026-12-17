import Foundation

/// Why a ban-list import was rejected. Every case names the exact problem
/// (field, format, entry index) so the UI can tell the user what to fix
/// instead of failing with a generic decode error. Nothing is imported
/// partially: either the whole document validates or nothing changes.
public enum BanListImportError: Error, Equatable, Sendable {
    case emptyFile
    case fileTooLarge(limitBytes: Int)
    case invalidJSON
    case rootNotObject
    case unknownField(String)
    case missingField(String)
    case invalidFieldType(field: String)
    case unsupportedSchemaVersion(Int)
    case invalidUpdatedAt(String)
    case emptyBanList
    case tooManyEntries(limit: Int)
    case invalidEntry(format: String, index: Int, reason: EntryReason)
    case duplicateEntry(format: String, index: Int)

    public enum EntryReason: Equatable, Sendable {
        case notObject
        case unknownField(String)
        case missingCardName
        case emptyCardName
        case cardNameTooLong
        case invalidSetAbbreviation
        case invalidDeckLimitID
    }
}

/// Validates a user-supplied ban-list JSON document (schema version 1,
/// documented in `Docs/architecture/ban-list.md`). Strict on purpose:
/// unknown fields, wrong types, duplicates and oversized documents are
/// rejected rather than silently dropped, because a silently ignored
/// entry would read as "not banned" in deck validation.
public struct ParseBanListDocumentUseCase: Sendable {
    public static let maxFileBytes = 262_144
    public static let maxEntries = 500
    public static let maxCardNameLength = 80
    public static let maxSourceLength = 120

    private static let rootFields: Set<String> = [
        "schemaVersion", "source", "updatedAt", "standard", "expanded"
    ]
    private static let entryFields: Set<String> = [
        "cardName", "setAbbreviation", "deckLimitID"
    ]

    public init() {}

    public func execute(data: Data) throws -> BanListDocument {
        guard !data.isEmpty else { throw BanListImportError.emptyFile }
        guard data.count <= Self.maxFileBytes else {
            throw BanListImportError.fileTooLarge(limitBytes: Self.maxFileBytes)
        }
        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw BanListImportError.invalidJSON
        }
        guard let root = parsed as? [String: Any] else {
            throw BanListImportError.rootNotObject
        }
        for field in root.keys.sorted() where !Self.rootFields.contains(field) {
            throw BanListImportError.unknownField(field)
        }

        let schemaVersion = try parseSchemaVersion(root)
        let source = try parseSource(root)
        let updatedAt = try parseUpdatedAt(root)
        let standard = try parseEntries(root, format: "standard")
        let expanded = try parseEntries(root, format: "expanded")

        guard standard.count + expanded.count <= Self.maxEntries else {
            throw BanListImportError.tooManyEntries(limit: Self.maxEntries)
        }
        guard !standard.isEmpty || !expanded.isEmpty else {
            throw BanListImportError.emptyBanList
        }
        return BanListDocument(
            schemaVersion: schemaVersion,
            source: source,
            updatedAt: updatedAt,
            standard: standard,
            expanded: expanded
        )
    }

    // MARK: - Fields

    private func parseSchemaVersion(_ root: [String: Any]) throws -> Int {
        guard let raw = root["schemaVersion"] else {
            throw BanListImportError.missingField("schemaVersion")
        }
        guard let number = raw as? NSNumber, !isBoolean(number),
              number.doubleValue == Double(number.intValue)
        else {
            throw BanListImportError.invalidFieldType(field: "schemaVersion")
        }
        guard number.intValue == BanListDocument.currentSchemaVersion else {
            throw BanListImportError.unsupportedSchemaVersion(number.intValue)
        }
        return number.intValue
    }

    private func parseSource(_ root: [String: Any]) throws -> String? {
        guard let raw = root["source"], !(raw is NSNull) else { return nil }
        guard let value = raw as? String else {
            throw BanListImportError.invalidFieldType(field: "source")
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= Self.maxSourceLength else {
            throw BanListImportError.invalidFieldType(field: "source")
        }
        return trimmed.isEmpty ? nil : trimmed
    }

    private func parseUpdatedAt(_ root: [String: Any]) throws -> String? {
        guard let raw = root["updatedAt"], !(raw is NSNull) else { return nil }
        guard let value = raw as? String else {
            throw BanListImportError.invalidFieldType(field: "updatedAt")
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValidDateString(trimmed) else {
            throw BanListImportError.invalidUpdatedAt(trimmed)
        }
        return trimmed
    }

    private static func isValidDateString(_ value: String) -> Bool {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        guard let date = formatter.date(from: value) else { return false }
        return formatter.string(from: date) == value
    }

    // MARK: - Entries

    private func parseEntries(
        _ root: [String: Any],
        format: String
    ) throws -> [FormatBanList.Entry] {
        guard let raw = root[format], !(raw is NSNull) else { return [] }
        guard let array = raw as? [Any] else {
            throw BanListImportError.invalidFieldType(field: format)
        }
        var entries: [FormatBanList.Entry] = []
        var seen: Set<String> = []
        for (index, element) in array.enumerated() {
            let entry = try parseEntry(element, format: format, index: index)
            let key = [
                entry.cardName.normalizedForSearch,
                entry.setAbbreviation?.uppercased() ?? "",
                entry.deckLimitID ?? ""
            ].joined(separator: "|")
            guard seen.insert(key).inserted else {
                throw BanListImportError.duplicateEntry(format: format, index: index)
            }
            entries.append(entry)
        }
        return entries
    }

    private func parseEntry(
        _ element: Any,
        format: String,
        index: Int
    ) throws -> FormatBanList.Entry {
        let location = EntryLocation(format: format, index: index)
        guard let object = element as? [String: Any] else {
            throw location.error(.notObject)
        }
        for field in object.keys.sorted() where !Self.entryFields.contains(field) {
            throw location.error(.unknownField(field))
        }
        guard let rawName = object["cardName"], !(rawName is NSNull) else {
            throw location.error(.missingCardName)
        }
        guard let name = rawName as? String else {
            throw location.error(.missingCardName)
        }
        let cardName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cardName.isEmpty else { throw location.error(.emptyCardName) }
        guard cardName.count <= Self.maxCardNameLength else {
            throw location.error(.cardNameTooLong)
        }
        let setAbbreviation = try parseSetAbbreviation(object, location: location)
        let deckLimitID = try parseDeckLimitID(object, location: location)
        return FormatBanList.Entry(
            cardName: cardName,
            setAbbreviation: setAbbreviation,
            deckLimitID: deckLimitID
        )
    }

    private func parseSetAbbreviation(
        _ object: [String: Any],
        location: EntryLocation
    ) throws -> String? {
        guard let raw = object["setAbbreviation"], !(raw is NSNull) else { return nil }
        guard let value = raw as? String else {
            throw location.error(.invalidSetAbbreviation)
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        guard (1...10).contains(trimmed.count),
              trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) })
        else {
            throw location.error(.invalidSetAbbreviation)
        }
        return trimmed
    }

    private func parseDeckLimitID(
        _ object: [String: Any],
        location: EntryLocation
    ) throws -> String? {
        guard let raw = object["deckLimitID"], !(raw is NSNull) else { return nil }
        guard let value = raw as? String else {
            throw location.error(.invalidDeckLimitID)
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 120 else {
            throw location.error(.invalidDeckLimitID)
        }
        return trimmed
    }

    /// Typed location of one entry, so validation helpers report the exact
    /// format/index without closure-parameterised error construction.
    private struct EntryLocation {
        let format: String
        let index: Int

        func error(_ reason: BanListImportError.EntryReason) -> BanListImportError {
            .invalidEntry(format: format, index: index, reason: reason)
        }
    }

    private func isBoolean(_ number: NSNumber) -> Bool {
        String(cString: number.objCType) == "c"
    }
}
