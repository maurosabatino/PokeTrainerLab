import Foundation

/// Extracts decklist-shaped text from a fetched page or plain-text file.
///
/// Honest scope: this reads static HTML only — JavaScript is never
/// executed, so a page that renders its list client-side yields no
/// decklist and the caller must say so (paste the text instead). RK9
/// pages are not scraped: their terms forbid automated extraction.
///
/// Within static HTML it understands, in decreasing specificity:
/// `<pre>`/`<code>`/`<textarea>` blocks (attributes included), elements
/// whose `class`/`id`/`data-*` attributes name a decklist, attribute
/// values that themselves contain a list, table rows (cells joined),
/// list items, `<br>` variants with attributes, block-tag line breaks,
/// and named/numeric HTML entities. Candidates are scored with the
/// real decklist parser, and the winning block is trimmed to the
/// segment between its first and last decklist-shaped line so page
/// chrome does not pollute the import preview.
public struct ExtractDecklistTextUseCase: Sendable {
    public init() {}

    /// Returns the extracted text, or `nil` when no candidate block
    /// parses to at least one card line.
    public func execute(fetchedText: String) -> String? {
        let parser = ParseDeckImportUseCase()
        var best: (text: String, score: Int)?
        for candidate in candidateBlocks(from: fetchedText) {
            let segment = decklistSegment(in: candidate)
            let parsed = parser.execute(text: segment)
            guard !parsed.lines.isEmpty else { continue }
            // Prefer more parsed cards, then fewer ignored lines.
            let score = parsed.totalCards * 1000 + parsed.lines.count * 10 - parsed.ignoredLines.count
            if best == nil || score > (best?.score ?? Int.min) {
                best = (segment, score)
            }
        }
        return best?.text
    }

    // MARK: - Candidates

    private func candidateBlocks(from text: String) -> [String] {
        guard text.contains("<") else { return [text] }
        var blocks: [String] = []
        for tag in ["pre", "code", "textarea"] {
            blocks.append(contentsOf: contents(ofTag: tag, in: text))
        }
        blocks.append(contentsOf: decklistAttributeBlocks(in: text))
        blocks.append(contentsOf: decklistAttributeValues(in: text))
        blocks.append(contentsOf: contents(ofTag: "table", in: text))
        blocks.append(strippingTags(from: text))
        return blocks.map(decodeHTMLEntities)
    }

    /// Inner HTML of every `<tag …>…</tag>`, attributes included.
    /// The character after the tag name must end the name, so `<prefix>`
    /// is not mistaken for `<pre>`.
    private func contents(ofTag tag: String, in text: String) -> [String] {
        var results: [String] = []
        var searchRange = text.startIndex..<text.endIndex
        while let open = text.range(of: "<\(tag)", options: .caseInsensitive, range: searchRange) {
            let afterName = open.upperBound
            guard afterName < text.endIndex,
                  text[afterName] == ">" || text[afterName].isWhitespace || text[afterName] == "/"
            else {
                searchRange = afterName..<text.endIndex
                continue
            }
            guard let openEnd = text.range(of: ">", range: afterName..<text.endIndex),
                  let close = text.range(
                      of: "</\(tag)>", options: .caseInsensitive,
                      range: openEnd.upperBound..<text.endIndex
                  )
            else { break }
            results.append(strippingTags(from: String(text[openEnd.upperBound..<close.lowerBound])))
            searchRange = close.upperBound..<text.endIndex
        }
        return results
    }

    /// Elements whose opening tag names a decklist in class/id/data
    /// attributes, e.g. `<div class="decklist">…</div>` (Limitless-style
    /// markup). Nested same-tag elements truncate the block at the
    /// first close; the whole-page candidate still covers that case.
    private func decklistAttributeBlocks(in text: String) -> [String] {
        var results: [String] = []
        let pattern =
            #"<([A-Za-z][A-Za-z0-9]*)\b[^>]*(?:class|id|data-[A-Za-z-]+)\s*=\s*"[^"]*(?:decklist|deck-list|deck_list)[^"]*"[^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return results
        }
        let range = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: range) {
            guard let tagRange = Range(match.range(at: 1), in: text),
                  let openRange = Range(match.range, in: text)
            else { continue }
            let tag = String(text[tagRange])
            guard let close = text.range(
                of: "</\(tag)>", options: .caseInsensitive,
                range: openRange.upperBound..<text.endIndex
            ) else { continue }
            results.append(strippingTags(from: String(text[openRange.upperBound..<close.lowerBound])))
        }
        return results
    }

    /// Attribute values that themselves carry a list, e.g.
    /// `data-decklist="4 Dreepy TWM 128&#10;…"`.
    private func decklistAttributeValues(in text: String) -> [String] {
        var results: [String] = []
        let pattern = #"(?:data-[A-Za-z-]*deck[A-Za-z-]*|title)\s*=\s*"([^"]{8,})""#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return results
        }
        let range = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: range) {
            guard let valueRange = Range(match.range(at: 1), in: text) else { continue }
            let value = decodeHTMLEntities(String(text[valueRange]))
            if value.contains("\n") || value.contains("&#10;") {
                results.append(value)
            }
        }
        return results
    }

    // MARK: - Tag stripping

    private func strippingTags(from text: String) -> String {
        var result = text
        // Comments and non-content bodies first.
        result = replacing(#"<!--.*?-->"#, in: result, with: " ")
        for tag in ["script", "style", "noscript", "svg", "head"] {
            result = replacing(
                "<\(tag)\\b[^>]*>.*?</\(tag)>", in: result, with: " ",
                options: [.caseInsensitive, .dotMatchesLineSeparators]
            )
        }
        // Line breaks: <br> with any attributes, block-level closes,
        // table rows and list items.
        result = replacing(#"<br\b[^>]*/?>"#, in: result, with: "\n", options: .caseInsensitive)
        result = replacing(
            #"</(?:p|div|li|tr|section|article|header|footer|main|table|ul|ol|h[1-6]|blockquote)>"#,
            in: result, with: "\n", options: .caseInsensitive
        )
        // Table cells and inline boundaries become spaces, so a row
        // `4 | Dreepy | TWM | 128` rejoins into one card line.
        result = replacing(#"</?(?:td|th)\b[^>]*>"#, in: result, with: " ", options: .caseInsensitive)
        result = replacing(#"<[^>]+>"#, in: result, with: " ")
        return result
    }

    private func replacing(
        _ pattern: String, in text: String, with replacement: String,
        options: NSRegularExpression.Options = [.dotMatchesLineSeparators]
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return text
        }
        return regex.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text), withTemplate: replacement
        )
    }

    // MARK: - Entities

    private func decodeHTMLEntities(_ text: String) -> String {
        var result = text
        // Numeric entities, decimal and hex (covers &#10; newlines,
        // &#39; apostrophes, &#233; é, …).
        result = decodeNumericEntities(result)
        let named: [String: String] = [
            "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&apos;": "'",
            "&nbsp;": " ", "&eacute;": "é", "&egrave;": "è", "&agrave;": "à",
            "&ugrave;": "ù", "&igrave;": "ì", "&ograve;": "ò", "&ccedil;": "ç",
            "&ntilde;": "ñ", "&auml;": "ä", "&ouml;": "ö", "&uuml;": "ü",
            "&szlig;": "ß", "&rsquo;": "'", "&lsquo;": "'", "&rdquo;": "\"",
            "&ldquo;": "\"", "&hellip;": "…", "&ndash;": "–", "&mdash;": "—",
            "&times;": "×", "&middot;": "·"
        ]
        for (entity, value) in named {
            result = result.replacingOccurrences(of: entity, with: value)
        }
        // &amp; last, so `&amp;#39;` stays literal text.
        return result.replacingOccurrences(of: "&amp;", with: "&")
    }

    private func decodeNumericEntities(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"&#(x[0-9A-Fa-f]+|\d+);"#) else {
            return text
        }
        var result = ""
        var lastEnd = text.startIndex
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let matchRange = Range(match.range, in: text),
                  let codeRange = Range(match.range(at: 1), in: text)
            else { continue }
            result += text[lastEnd..<matchRange.lowerBound]
            let code = String(text[codeRange])
            let value = code.hasPrefix("x")
                ? UInt32(code.dropFirst(), radix: 16)
                : UInt32(code, radix: 10)
            if let value, let scalar = Unicode.Scalar(value) {
                result.unicodeScalars.append(scalar)
            } else {
                result += text[matchRange]
            }
            lastEnd = matchRange.upperBound
        }
        result += text[lastEnd...]
        return result
    }

    // MARK: - Segment trimming

    /// Keeps the lines between the first and last decklist-shaped line
    /// (card, section header or total footer), collapsing runs of
    /// whitespace inside each line.
    private func decklistSegment(in text: String) -> String {
        let lines = text.components(separatedBy: .newlines).map { line in
            line.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        }
        let shaped = lines.indices.filter { isDecklistShaped(lines[$0]) }
        guard let first = shaped.first, let last = shaped.last else {
            return lines.filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return lines[first...last].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private func isDecklistShaped(_ line: String) -> Bool {
        guard !line.isEmpty else { return false }
        let folded = line.normalizedForSearch
        let headerWords = [
            "pokemon", "trainer", "allenatore", "allenatori", "dresseur",
            "entrenador", "treinador", "energy", "energia", "energie",
            "total cards", "totale carte", "unresolved"
        ]
        if headerWords.contains(where: { folded.hasPrefix($0) }) {
            return true
        }
        let stripped = ParseDeckImportUseCase.strippingDecorations(line)
        return ParseDeckImportUseCase.firstMatch(
            #"^(?:\(\d{1,3}\)|[xX×]?\s*\d{1,3}\s*[xX×]?)\s+\S"#, in: stripped
        ) != nil
    }
}
