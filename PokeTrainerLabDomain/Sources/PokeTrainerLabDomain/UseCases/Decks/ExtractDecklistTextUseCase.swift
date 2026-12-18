import Foundation

/// Extracts decklist-shaped text from a fetched page or plain-text file.
///
/// Honest scope: this handles plain text and simple HTML (the decklist in a
/// `<pre>`/`<code>` block, or lines separated by `<br>`/block tags). Pages
/// that render the list with JavaScript yield no decklist lines and the
/// caller must say so instead of importing garbage. RK9 pages are not
/// scraped: their terms forbid automated extraction, so a URL import that
/// finds no list tells the user to paste the text instead.
public struct ExtractDecklistTextUseCase: Sendable {
    public init() {}

    /// Returns the extracted text, or `nil` when no line looks like a
    /// decklist entry (`<quantity> <name> <set> <number>`).
    public func execute(fetchedText: String) -> String? {
        let candidates = candidateBlocks(from: fetchedText)
        let best = candidates.max { decklistLineCount(in: $0) < decklistLineCount(in: $1) }
        guard let best, decklistLineCount(in: best) > 0 else { return nil }
        return best.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func candidateBlocks(from text: String) -> [String] {
        guard text.contains("<") else { return [text] }
        var blocks: [String] = []
        for tag in ["pre", "code", "textarea"] {
            blocks.append(contentsOf: contents(ofTag: tag, in: text))
        }
        let explicitBlocks = blocks.map(decodeHTMLEntities).filter { decklistLineCount(in: $0) > 0 }
        return explicitBlocks.isEmpty ? [decodeHTMLEntities(strippingTags(from: text))] : explicitBlocks
    }

    private func contents(ofTag tag: String, in text: String) -> [String] {
        var results: [String] = []
        var searchRange = text.startIndex ..< text.endIndex
        while let open = text.range(of: "<\(tag)", options: .caseInsensitive, range: searchRange),
              let openEnd = text.range(of: ">", range: open.upperBound ..< text.endIndex),
              let close = text.range(
                  of: "</\(tag)>", options: .caseInsensitive,
                  range: openEnd.upperBound ..< text.endIndex
              ) {
            results.append(strippingTags(from: String(text[openEnd.upperBound ..< close.lowerBound])))
            searchRange = close.upperBound ..< text.endIndex
        }
        return results
    }

    private func strippingTags(from text: String) -> String {
        var result = text
        for tag in ["<br>", "<br/>", "<br />", "</p>", "</div>", "</li>", "</tr>"] {
            result = result.replacingOccurrences(of: tag, with: "\n", options: .caseInsensitive)
        }
        // Drop script/style bodies before generic tag stripping.
        for tag in ["script", "style"] {
            while let open = result.range(of: "<\(tag)", options: .caseInsensitive),
                  let close = result.range(
                      of: "</\(tag)>", options: .caseInsensitive,
                      range: open.upperBound ..< result.endIndex
                  ) {
                result.removeSubrange(open.lowerBound ..< close.upperBound)
            }
        }
        return result.replacingOccurrences(
            of: "<[^>]+>", with: " ", options: .regularExpression
        )
    }

    private func decodeHTMLEntities(_ text: String) -> String {
        var result = text
        let entities = [
            "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"",
            "&#39;": "'", "&apos;": "'", "&nbsp;": " "
        ]
        for (entity, value) in entities {
            result = result.replacingOccurrences(of: entity, with: value)
        }
        return result
    }

    private func decklistLineCount(in text: String) -> Int {
        text.components(separatedBy: .newlines).filter { line in
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: " ")
            guard parts.count >= 4, let quantity = Int(parts[0]) else { return false }
            return (1...60).contains(quantity) && parts.last?.contains(where: \.isNumber) == true
        }.count
    }
}
