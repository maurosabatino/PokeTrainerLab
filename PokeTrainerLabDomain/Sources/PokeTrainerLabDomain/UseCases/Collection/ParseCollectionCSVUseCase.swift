import Foundation

public struct ParseCollectionCSVUseCase: Sendable {
    public init() {}

    public func execute(_ text: String) throws -> ParsedCollectionImport {
        let text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}"))
        let header = text.prefix { $0 != "\n" }
        let delimiter: Character = header.contains(";") ? ";" : ","
        let records = try records(text, delimiter: delimiter)
        guard let first = records.first else { throw CollectionImportError.invalidHeaders }
        let headers = first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let required = ["type", "locale", "id", "number", "name", "variant", "quantity"]
        guard Set(headers).count == headers.count, required.allSatisfy(headers.contains) else {
            throw CollectionImportError.invalidHeaders
        }
        let positions = Dictionary(uniqueKeysWithValues: headers.enumerated().map { ($1, $0) })
        var rows: [CollectionImportRow] = []
        var issues: [CollectionImportIssue] = []
        var skipped = 0
        var zeroQuantity = 0
        var nonCollection = 0
        var total = 0
        for (offset, fields) in records.dropFirst().enumerated() {
            let line = offset + 2
            total += 1
            let isBlankRow = fields.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
            if isBlankRow {
                skipped += 1
                continue
            }
            func value(_ key: String) -> String {
                guard let index = positions[key], index < fields.count else { return "" }
                return fields[index].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard fields.count == headers.count else {
                issues.append(.init(line: line, name: value("name"), reason: .invalidRow))
                continue
            }
            guard value("type").lowercased() == "collection" else {
                nonCollection += 1
                continue
            }
            guard let quantity = Int(value("quantity")), (0 ... 1_000_000).contains(quantity) else {
                issues.append(.init(line: line, name: value("name"), reason: .invalidRow))
                continue
            }
            guard quantity > 0 else {
                zeroQuantity += 1
                continue
            }
            guard !value("id").isEmpty, !value("number").isEmpty, !value("variant").isEmpty else {
                issues.append(.init(line: line, name: value("name"), reason: .invalidRow))
                continue
            }
            rows.append(CollectionImportRow(
                line: line, cardID: value("id"), number: value("number"), name: value("name"),
                locale: value("locale"), variant: value("variant"), quantity: quantity,
                category: value("category"), series: value("series"),
                setName: value("set"), rarity: value("rarity"),
                priceEUR: Self.priceEUR(value("price")),
                notes: (1...5).map { value("note \($0)") }.filter { !$0.isEmpty }
            ))
        }
        return ParsedCollectionImport(
            rows: rows, issues: issues, skippedRows: skipped, totalRows: total,
            zeroQuantityRows: zeroQuantity, nonCollectionRows: nonCollection
        )
    }

    /// Dex writes localized money (`0,03 €`, NBSP, `—` for none).
    /// Only euro amounts become a ledger price; anything else is
    /// declared as no price instead of being guessed.
    static func priceEUR(_ raw: String) -> Double? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != "—", text != "-" else { return nil }
        let isEuro = text.contains("€") || text.lowercased().contains("eur")
        guard isEuro else { return nil }
        text = text.replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: "EUR", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
        if text.contains(",") {
            text = text.replacingOccurrences(of: ".", with: "")
                .replacingOccurrences(of: ",", with: ".")
        }
        guard let value = Double(text), value.isFinite, value >= 0 else { return nil }
        return value
    }

    /// Quoted delimiters, escaped quotes and multiline fields are supported.
    private func records(_ text: String, delimiter: Character) throws -> [[String]] {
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
                guard records.count <= 100_000 else { throw CollectionImportError.fileTooLarge }
                fields = []
                field = ""
                closedQuote = false
            } else if character == "\"", field.isEmpty, !closedQuote {
                quoted = true
            } else {
                guard !closedQuote, character != "\"" else { throw CollectionImportError.invalidCSV }
                field.append(character)
            }
        }
        guard !quoted else { throw CollectionImportError.invalidCSV }
        if !field.isEmpty || !fields.isEmpty || closedQuote {
            records.append(fields + [field])
        }
        return records
    }
}
