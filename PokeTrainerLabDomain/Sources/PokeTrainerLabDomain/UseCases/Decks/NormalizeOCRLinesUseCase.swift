import Foundation

/// Cleans on-device OCR lines before they reach the existing decklist
/// parser: common OCR confusions in the quantity/set-code slots only
/// (letter O vs zero, l/I vs 1 in the leading quantity), bullet and
/// checkbox noise, and duplicated whitespace. Card names are never
/// rewritten: the confirmation preview is where the user corrects them.
public struct NormalizeOCRLinesUseCase: Sendable {
    /// Bounds on raw OCR output: a decklist photo yields at most a few
    /// dozen real lines, so anything past these caps is noise that must
    /// not become hundreds of editable rows in the confirmation form.
    public static let maxLines = 200
    public static let maxLineCharacters = 500

    public init() {}

    public struct Output: Sendable, Hashable {
        /// Lines the existing parser can read as card lines or headers.
        public let candidateLines: [String]
        /// Lines kept aside for the preview instead of being dropped.
        public let unrecognizedLines: [String]

        public init(candidateLines: [String], unrecognizedLines: [String]) {
            self.candidateLines = candidateLines
            self.unrecognizedLines = unrecognizedLines
        }

        public var decklistText: String { candidateLines.joined(separator: "\n") }
    }

    public func execute(recognizedLines: [String]) -> Output {
        var candidates: [String] = []
        var unrecognized: [String] = []
        let parser = ParseDeckImportUseCase()
        for raw in recognizedLines.prefix(Self.maxLines) {
            let cleaned = Self.clean(String(raw.prefix(Self.maxLineCharacters)))
            guard !cleaned.isEmpty else { continue }
            if Self.isSectionHeader(cleaned) || !parser.execute(text: cleaned).lines.isEmpty {
                candidates.append(cleaned)
            } else {
                unrecognized.append(cleaned)
            }
        }
        return Output(candidateLines: candidates, unrecognizedLines: unrecognized)
    }

    static func clean(_ raw: String) -> String {
        var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for bullet in ["•", "·", "-", "–", "□", "☐", "✓"] where line.hasPrefix(bullet) {
            line = String(line.dropFirst(bullet.count)).trimmingCharacters(in: .whitespaces)
        }
        // "4x Name" / "4× Name" -> "4 Name" for the existing parser.
        if let match = line.range(of: #"^([0-9]+)\s*[xX×]\s+"#, options: .regularExpression) {
            let quantity = line[match].filter(\.isNumber)
            line = "\(quantity) " + String(line[match.upperBound...])
        }
        // Leading quantity OCR confusions: l/I/| -> 1, O -> 0.
        let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        if parts.count == 2, parts[0].count <= 2,
           parts[0].allSatisfy({ "0123456789lIO|".contains($0) }),
           parts[0].contains(where: { "lIO|".contains($0) }) {
            let fixed = parts[0]
                .replacingOccurrences(of: "l", with: "1")
                .replacingOccurrences(of: "I", with: "1")
                .replacingOccurrences(of: "|", with: "1")
                .replacingOccurrences(of: "O", with: "0")
            if Int(fixed) != nil {
                line = "\(fixed) \(parts[1])"
            }
        }
        return line.split(separator: " ").joined(separator: " ")
    }

    static func isSectionHeader(_ line: String) -> Bool {
        let normalized = line.normalizedForSearch
        let headers = ["pokemon:", "trainer:", "allenatore:", "allenatori:",
                       "carte allenatore:", "energy:", "energia:", "energie:"]
        return headers.contains { normalized.hasPrefix($0) }
    }
}
