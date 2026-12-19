import Foundation

/// Standalone deck files: CSV and JSON flavours of one deck, distinct
/// from the whole-library backup. Both carry unresolved/unknown rows
/// with an explicit `status`, so a round-trip never loses them.
///
/// Import is defensive: the input is untrusted, so byte/row/field caps
/// apply, quantities must be in `1...60`, and invalid CSV rows land in
/// `ignoredLines` (visible in the preview) while a structurally
/// invalid JSON document is rejected whole with a typed error.
public struct DeckFileImport: Sendable, Hashable {
    public let suggestedName: String?
    public let result: DeckImportResult

    public init(suggestedName: String?, result: DeckImportResult) {
        self.suggestedName = suggestedName
        self.result = result
    }
}

public enum DeckFileImportError: Error, Sendable, Hashable {
    case empty
    case tooLarge(limitCharacters: Int)
    case invalidCSVHeader
    case invalidJSON
    case unsupportedSchemaVersion(Int)
    case invalidDocument(String)
}

public struct ParseDeckFileUseCase: Sendable {
    public static let maxFileCharacters = 1_000_000
    public static let maxRows = 500
    public static let jsonFormatIdentifier = "poke-trainerlab-deck"
    public static let jsonSchemaVersion = 1

    public init() {}

    /// Auto-detects JSON (`{…}`), CSV (header or positional rows) and
    /// plain decklist text, so paste and file import share one path.
    public func execute(text: String) throws -> DeckFileImport {
        let stripped = Self.strippingBOM(text)
        let trimmed = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DeckFileImportError.empty }
        guard stripped.count <= Self.maxFileCharacters else {
            throw DeckFileImportError.tooLarge(limitCharacters: Self.maxFileCharacters)
        }
        if trimmed.hasPrefix("{") {
            return try parseJSON(text: stripped)
        }
        if Self.looksLikeCSV(trimmed) {
            return try parseCSV(text: stripped)
        }
        return DeckFileImport(
            suggestedName: nil,
            result: ParseDeckImportUseCase().execute(text: stripped)
        )
    }

    // MARK: - CSV import

    public func parseCSV(text: String) throws -> DeckFileImport {
        let stripped = Self.strippingBOM(text)
        guard stripped.count <= Self.maxFileCharacters else {
            throw DeckFileImportError.tooLarge(limitCharacters: Self.maxFileCharacters)
        }
        let normalized = stripped
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let delimiter = Self.csvDelimiter(in: normalized)
        let records = try Self.csvRecords(normalized, delimiter: delimiter)
        guard let first = records.first else { throw DeckFileImportError.empty }

        var positions: [String: Int] = [:]
        var dataRecords = records
        if let headerPositions = Self.headerPositions(first) {
            positions = headerPositions
            dataRecords = Array(records.dropFirst())
        } else if Self.isPositionalRow(first) {
            positions = ["quantity": 0, "name": 1, "setcode": 2, "collectornumber": 3, "section": 4]
        } else {
            throw DeckFileImportError.invalidCSVHeader
        }
        guard dataRecords.count <= Self.maxRows else {
            throw DeckFileImportError.tooLarge(limitCharacters: Self.maxFileCharacters)
        }

        var lines: [DeckImportLine] = []
        var ignored: [String] = []
        for fields in dataRecords {
            if fields.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                continue
            }
            func value(_ key: String) -> String {
                guard let index = positions[key], index < fields.count else { return "" }
                return fields[index].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let rawRow = fields.joined(separator: String(delimiter))
            guard let quantity = Int(value("quantity")),
                  ParseDeckImportUseCase.quantityRange.contains(quantity),
                  !value("name").isEmpty,
                  value("name").count <= ParseDeckImportUseCase.maxNameCharacters,
                  value("setcode").count <= ParseDeckImportUseCase.maxSetCodeCharacters,
                  value("collectornumber").count <= ParseDeckImportUseCase.maxCollectorNumberCharacters,
                  value("setcode").isEmpty == value("collectornumber").isEmpty
            else {
                ignored.append(String(rawRow.prefix(ParseDeckImportUseCase.maxLineCharacters)))
                continue
            }
            lines.append(DeckImportLine(
                quantity: quantity,
                name: value("name"),
                setCode: value("setcode").uppercased(),
                collectorNumber: DeckImportReferenceNormalizer.numerator(of: value("collectornumber")),
                section: Self.section(from: value("section"))
            ))
        }
        return DeckFileImport(
            suggestedName: nil,
            result: DeckImportResult(
                lines: DeckImportLine.mergingDuplicates(lines),
                ignoredLines: ignored
            )
        )
    }

    // MARK: - JSON import

    public func parseJSON(text: String) throws -> DeckFileImport {
        let stripped = Self.strippingBOM(text)
        guard stripped.count <= Self.maxFileCharacters else {
            throw DeckFileImportError.tooLarge(limitCharacters: Self.maxFileCharacters)
        }
        guard let data = stripped.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any]
        else { throw DeckFileImportError.invalidJSON }

        let allowedRootKeys: Set<String> = ["format", "schemaVersion", "name", "cards"]
        if let unknown = root.keys.first(where: { !allowedRootKeys.contains($0) }) {
            throw DeckFileImportError.invalidDocument("unknown field: \(unknown)")
        }
        if let format = root["format"] {
            guard let format = format as? String, format == Self.jsonFormatIdentifier else {
                throw DeckFileImportError.invalidDocument("format")
            }
        }
        if let versionValue = root["schemaVersion"] {
            guard let version = Self.integer(versionValue) else {
                throw DeckFileImportError.invalidDocument("schemaVersion")
            }
            guard version == Self.jsonSchemaVersion else {
                throw DeckFileImportError.unsupportedSchemaVersion(version)
            }
        }
        var suggestedName: String?
        if let nameValue = root["name"] {
            guard let name = nameValue as? String,
                  name.count <= ParseDeckImportUseCase.maxNameCharacters
            else { throw DeckFileImportError.invalidDocument("name") }
            suggestedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if suggestedName?.isEmpty == true { suggestedName = nil }
        }
        guard let cards = root["cards"] as? [Any] else {
            throw DeckFileImportError.invalidDocument("cards")
        }
        guard cards.count <= Self.maxRows else {
            throw DeckFileImportError.tooLarge(limitCharacters: Self.maxFileCharacters)
        }

        let allowedCardKeys: Set<String> = [
            "quantity", "name", "setCode", "collectorNumber", "section", "status", "variantID"
        ]
        var lines: [DeckImportLine] = []
        for (index, entry) in cards.enumerated() {
            guard let card = entry as? [String: Any] else {
                throw DeckFileImportError.invalidDocument("cards[\(index)]")
            }
            if let unknown = card.keys.first(where: { !allowedCardKeys.contains($0) }) {
                throw DeckFileImportError.invalidDocument("cards[\(index)]: unknown field: \(unknown)")
            }
            guard let quantityValue = card["quantity"],
                  let quantity = Self.integer(quantityValue),
                  ParseDeckImportUseCase.quantityRange.contains(quantity),
                  let name = card["name"] as? String,
                  !name.trimmingCharacters(in: .whitespaces).isEmpty,
                  name.count <= ParseDeckImportUseCase.maxNameCharacters
            else { throw DeckFileImportError.invalidDocument("cards[\(index)]") }

            func optionalString(_ key: String, maxCharacters: Int) throws -> String {
                guard let raw = card[key] else { return "" }
                guard let value = raw as? String, value.count <= maxCharacters else {
                    throw DeckFileImportError.invalidDocument("cards[\(index)].\(key)")
                }
                return value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let setCode = try optionalString("setCode", maxCharacters: ParseDeckImportUseCase.maxSetCodeCharacters)
            let collectorNumber = try optionalString(
                "collectorNumber", maxCharacters: ParseDeckImportUseCase.maxCollectorNumberCharacters
            )
            let section = try optionalString("section", maxCharacters: 40)
            _ = try optionalString("status", maxCharacters: 40)
            _ = try optionalString("variantID", maxCharacters: 200)
            guard setCode.isEmpty == collectorNumber.isEmpty else {
                throw DeckFileImportError.invalidDocument("cards[\(index)]: setCode/collectorNumber")
            }
            lines.append(DeckImportLine(
                quantity: quantity,
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                setCode: setCode.uppercased(),
                collectorNumber: DeckImportReferenceNormalizer.numerator(of: collectorNumber),
                section: Self.section(from: section)
            ))
        }
        return DeckFileImport(
            suggestedName: suggestedName,
            result: DeckImportResult(
                lines: DeckImportLine.mergingDuplicates(lines),
                ignoredLines: []
            )
        )
    }

    // MARK: - Helpers

    private static func strippingBOM(_ text: String) -> String {
        text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }

    private static func integer(_ value: Any) -> Int? {
        guard let number = value as? NSNumber else { return nil }
        // JSON booleans bridge to NSNumber with objCType "c".
        guard String(cString: number.objCType) != "c" else { return nil }
        let double = number.doubleValue
        guard double.rounded() == double, abs(double) <= 1_000_000 else { return nil }
        return number.intValue
    }

    static func section(from rawValue: String) -> DeckSection {
        switch rawValue.normalizedForSearch {
        case "pokemon", "carte pokemon", "cartes pokemon", "pokemon karten",
             "cartas pokemon", "cartas de pokemon":
            .pokemon
        case "trainer", "trainers", "trainer cards", "allenatore", "allenatori",
             "carte allenatore", "dresseur", "dresseurs", "cartes dresseur",
             "trainerkarten", "entrenador", "entrenadores", "cartas de entrenador",
             "treinador", "treinadores", "cartas de treinador":
            .trainer
        case "energy", "energies", "energy cards", "energia", "energie",
             "carte energia", "cartes energie", "energiekarten", "energias",
             "cartas de energia":
            .energy
        default:
            .unknown
        }
    }

    private static func looksLikeCSV(_ trimmed: String) -> Bool {
        guard let firstLine = trimmed.split(whereSeparator: \.isNewline).first else { return false }
        let line = String(firstLine)
        if headerPositions(csvFields(line)) != nil { return true }
        // Positional CSV: `4,Dreepy,TWM,128` — but a decklist line has
        // spaces, not commas, so this cannot steal plain text.
        let fields = csvFields(line)
        return isPositionalRow(fields) && fields.count >= 4
    }

    private static func csvFields(_ line: String) -> [String] {
        let delimiter = line.contains(";") && !line.contains(",") ? ";" : ","
        return line.split(separator: Character(delimiter), omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func isPositionalRow(_ fields: [String]) -> Bool {
        guard fields.count >= 2, let quantity = Int(fields[0].trimmingCharacters(in: .whitespaces)) else {
            return false
        }
        return ParseDeckImportUseCase.quantityRange.contains(quantity)
            && !fields[1].trimmingCharacters(in: .whitespaces).isEmpty
    }

    private static let headerAliases: [String: String] = [
        "quantity": "quantity", "qty": "quantity", "count": "quantity", "copies": "quantity",
        "quantita": "quantity", "quantite": "quantity", "menge": "quantity",
        "cantidad": "quantity", "quantidade": "quantity",
        "name": "name", "card": "name", "cardname": "name", "nome": "name",
        "nom": "name", "karte": "name", "nombre": "name",
        "set": "setcode", "setcode": "setcode", "abbreviation": "setcode",
        "espansione": "setcode", "extension": "setcode", "erweiterung": "setcode",
        "expansion": "setcode", "expansao": "setcode",
        "collectornumber": "collectornumber", "number": "collectornumber",
        "numero": "collectornumber", "nummer": "collectornumber",
        "section": "section", "sezione": "section", "categorie": "section",
        "kategorie": "section", "categoria": "section",
        "status": "status", "stato": "status",
        "variantid": "variantid"
    ]

    private static func headerPositions(_ fields: [String]) -> [String: Int]? {
        var positions: [String: Int] = [:]
        for (index, field) in fields.enumerated() {
            let key = field.normalizedForSearch
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "_", with: "")
                .replacingOccurrences(of: "-", with: "")
            guard let canonical = headerAliases[key], positions[canonical] == nil else {
                return nil
            }
            positions[canonical] = index
        }
        guard positions["quantity"] != nil, positions["name"] != nil else { return nil }
        return positions
    }

    private static func csvDelimiter(in text: String) -> Character {
        guard let firstLine = text.split(whereSeparator: \.isNewline).first else { return "," }
        let line = String(firstLine)
        let semicolons = line.filter { $0 == ";" }.count
        let commas = line.filter { $0 == "," }.count
        return semicolons > commas ? ";" : ","
    }

    /// RFC 4180 records: quoted delimiters/newlines, escaped quotes.
    private static func csvRecords(_ text: String, delimiter: Character) throws -> [[String]] {
        var records: [[String]] = []
        var fields: [String] = []
        var field = ""
        var quoted = false
        var closedQuote = false
        var iterator = text.makeIterator()
        var pending: Character?
        while let character = pending ?? iterator.next() {
            pending = nil
            if quoted {
                if character == "\"" {
                    let next = iterator.next()
                    if next == "\"" {
                        field.append("\"")
                    } else {
                        quoted = false
                        closedQuote = true
                        pending = next
                    }
                } else {
                    field.append(character)
                }
            } else if character == delimiter {
                fields.append(field)
                field = ""
                closedQuote = false
            } else if character == "\n" {
                fields.append(field)
                records.append(fields)
                guard records.count <= maxRows + 1 else {
                    throw DeckFileImportError.tooLarge(limitCharacters: maxFileCharacters)
                }
                fields = []
                field = ""
                closedQuote = false
            } else if character == "\"", field.isEmpty, !closedQuote {
                quoted = true
            } else {
                guard !closedQuote, character != "\"" else {
                    throw DeckFileImportError.invalidDocument("csv quoting")
                }
                field.append(character)
            }
        }
        guard !quoted else { throw DeckFileImportError.invalidDocument("csv quoting") }
        if !field.isEmpty || !fields.isEmpty || closedQuote {
            records.append(fields + [field])
        }
        return records
    }
}

/// CSV flavour: one row per printing, `status` declares
/// resolved/unresolved/unknown rows.
public struct ExportDeckCSVUseCase: Sendable {
    public init() {}

    public func execute(deck: Deck, cardsByVariantID: [String: PokemonCard]) -> String {
        let header = "quantity,name,setCode,collectorNumber,section,status,variantID"
        let rows = DeckExportRows.make(deck: deck, cardsByVariantID: cardsByVariantID).map { row in
            [
                String(row.quantity), row.name, row.setCode, row.collectorNumber,
                row.section.rawValue, row.status.rawValue, row.variantID ?? ""
            ].map(CSVFieldEscaper.escape).joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\n") + "\n"
    }
}

/// JSON flavour: versioned standalone document (see
/// `ParseDeckFileUseCase.parseJSON` for the validated schema).
public struct ExportDeckJSONUseCase: Sendable {
    public init() {}

    private struct Document: Encodable {
        struct Card: Encodable {
            let quantity: Int
            let name: String
            let setCode: String
            let collectorNumber: String
            let section: String
            let status: String
            let variantID: String?
        }

        let format: String
        let schemaVersion: Int
        let name: String
        let cards: [Card]
    }

    public func execute(deck: Deck, cardsByVariantID: [String: PokemonCard]) throws -> Data {
        let document = Document(
            format: ParseDeckFileUseCase.jsonFormatIdentifier,
            schemaVersion: ParseDeckFileUseCase.jsonSchemaVersion,
            name: deck.name,
            cards: DeckExportRows.make(deck: deck, cardsByVariantID: cardsByVariantID).map { row in
                Document.Card(
                    quantity: row.quantity, name: row.name, setCode: row.setCode,
                    collectorNumber: row.collectorNumber, section: row.section.rawValue,
                    status: row.status.rawValue, variantID: row.variantID
                )
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(document)
    }

    public func executeText(deck: Deck, cardsByVariantID: [String: PokemonCard]) throws -> String {
        String(decoding: try execute(deck: deck, cardsByVariantID: cardsByVariantID), as: UTF8.self)
    }
}
