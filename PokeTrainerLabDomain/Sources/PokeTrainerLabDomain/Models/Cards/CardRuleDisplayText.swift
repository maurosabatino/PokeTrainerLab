import Foundation

/// Turns the catalog's inline display markup into readable text without
/// altering the underlying rule or interpreting it as executable HTML.
public enum CardRuleDisplayText {
    public static func plainText(_ source: String) -> String {
        guard source.contains("<") || source.contains("&") else { return source }
        var result = source
        if let matches = energySpans?.matches(in: result, range: NSRange(result.startIndex..., in: result)) {
            for match in matches.reversed() {
                guard let whole = Range(match.range, in: result),
                      let title = Range(match.range(at: 1), in: result),
                      !result[title].isEmpty else { continue }
                result.replaceSubrange(whole, with: String(result[title]))
            }
        }
        result = breaks?.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result),
                                                 withTemplate: "\n") ?? result
        result = tags?.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result),
                                               withTemplate: "") ?? result
        if let matches = entities?.matches(in: result, range: NSRange(result.startIndex..., in: result)) {
            for match in matches.reversed() {
                guard let whole = Range(match.range, in: result),
                      let body = Range(match.range(at: 1), in: result),
                      let value = entity(String(result[body])) else { continue }
                result.replaceSubrange(whole, with: value)
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let energySpans = try? NSRegularExpression(
        pattern: #"<span\b(?=[^>]*\bclass\s*=\s*["'][^"']*\benergy-symbol\b)[^>]*\btitle\s*=\s*["']([^"']*)["'][^>]*>[^<]*</span\s*>"#,
        options: .caseInsensitive
    )
    private static let breaks = try? NSRegularExpression(
        pattern: #"<(?:br\b[^>]*|/(?:p|div|li)\s*)>"#, options: .caseInsensitive
    )
    private static let tags = try? NSRegularExpression(
        pattern: #"</?[A-Za-z][A-Za-z0-9:-]*(?:\s+[^<>]*)?\s*/?>"#
    )
    private static let entities = try? NSRegularExpression(pattern: #"&([a-zA-Z]+|#[0-9]+|#[xX][0-9a-fA-F]+);"#)

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "times": "×", "ndash": "–", "mdash": "—", "rsquo": "’", "lsquo": "‘"
    ]

    private static func entity(_ name: String) -> String? {
        let lower = name.lowercased()
        if let entity = namedEntities[lower] { return entity }
        let number: UInt32?
        if lower.hasPrefix("#x") {
            number = UInt32(lower.dropFirst(2), radix: 16)
        } else if lower.hasPrefix("#") {
            number = UInt32(lower.dropFirst())
        } else {
            number = nil
        }
        return number.flatMap(UnicodeScalar.init).map(String.init)
    }
}
