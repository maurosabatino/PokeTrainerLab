import Foundation

/// RFC 4180 field escaping plus spreadsheet formula-injection
/// neutralisation, shared by every CSV export (match statistics,
/// collection).
///
/// Quoting alone does not stop formula injection: a cell whose text
/// starts with `=`, `+`, `-`, `@`, `|` or `%` (optionally after
/// leading spaces/tabs, which spreadsheets trim) is evaluated as a
/// formula/DDE command when the file is opened in Excel/Sheets —
/// labels and card names can come from imported/shared data, so they
/// are not trusted. Such fields get a leading apostrophe, the
/// spreadsheet "treat as text" marker. `\r` forces quoting too: an
/// unquoted carriage return splits the record on re-import.
public enum CSVFieldEscaper {
    public static func escape(_ field: String) -> String {
        var value = field
        let firstMeaningful = value.first { $0 != " " && $0 != "\t" }
        if let firstMeaningful, "=+-@|%".contains(firstMeaningful) {
            value = "'" + value
        }
        guard value.contains(",") || value.contains("\"")
            || value.contains("\n") || value.contains("\r")
        else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
