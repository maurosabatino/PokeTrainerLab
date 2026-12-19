import Foundation

/// Pure parser for text recognized on a physical card (VisionKit OCR lines,
/// or a code typed by hand in the manual fallback). It extracts the printed
/// set abbreviation and collector number when present and keeps plausible
/// card-name lines, dropping card boilerplate. It never guesses a card:
/// resolution against the catalog is `MatchScannedCardUseCase`'s job and
/// the user confirms every add.
public struct ParseScannedCardTextUseCase: Sendable {
    public init() {}

    public func execute(lines: [String]) -> ScannedCardReference {
        let cleaned = lines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let code = collectorCode(in: cleaned) ?? promoCode(in: cleaned)
        return ScannedCardReference(
            setAbbreviation: code?.setAbbreviation,
            collectorNumerator: code?.numerator,
            collectorDenominator: code?.denominator,
            nameCandidates: nameCandidates(in: cleaned),
            rawLines: cleaned
        )
    }

    private struct Code {
        let setAbbreviation: String?
        let numerator: String
        let denominator: String?
    }

    /// `OBF 125/197`, `125 / 197`, `TG12/TG30`, `025/198` and friends.
    private func collectorCode(in lines: [String]) -> Code? {
        let pattern = #"\b([A-Z]{0,4}\d{1,4})\s*/\s*([A-Z]{0,4}\d{1,4})\b"#
        for line in lines {
            let upper = line.uppercased()
            guard let match = firstMatch(of: pattern, in: upper),
                  let numerator = group(1, of: match, in: upper),
                  let denominator = group(2, of: match, in: upper),
                  isPlausibleCollectorCode(numerator: numerator, denominator: denominator)
            else { continue }
            let setAbbreviation = setAbbreviation(before: match.range, in: upper)
                ?? standaloneSetAbbreviation(in: lines)
            return Code(setAbbreviation: setAbbreviation, numerator: numerator, denominator: denominator)
        }
        return nil
    }

    /// Collector numbers are small (secret rares stay well under 1000);
    /// a pure-numeric pair like a copyright year range is not a code.
    private func isPlausibleCollectorCode(numerator: String, denominator: String) -> Bool {
        func numericPart(_ value: String) -> Int? {
            let digits = value.filter(\.isNumber)
            return digits.isEmpty ? nil : Int(digits)
        }
        guard let numeratorValue = numericPart(numerator),
              let denominatorValue = numericPart(denominator)
        else { return false }
        return numeratorValue <= 999 && denominatorValue <= 999
    }

    /// Promo codes printed without a denominator: `SWSH262`, `SVP 001`.
    private func promoCode(in lines: [String]) -> Code? {
        let pattern = #"\b(SWSH|SVP|MEP|HGSS|SM|XY|BW|DP|SV-P|S-P|SM-P|XY-P)\s?-?\s?(\d{1,3})\b"#
        for line in lines {
            let upper = line.uppercased()
            guard let match = firstMatch(of: pattern, in: upper),
                  let prefix = group(1, of: match, in: upper),
                  let numerator = group(2, of: match, in: upper)
            else { continue }
            return Code(setAbbreviation: prefix, numerator: numerator, denominator: nil)
        }
        return nil
    }

    /// The token right before the collector number on the same line, when it
    /// looks like a printed set abbreviation (`OBF 125/197`). A lone
    /// regulation mark or `HP` is not an abbreviation.
    private func setAbbreviation(before range: NSRange, in upperLine: String) -> String? {
        let prefix = (upperLine as NSString).substring(to: range.location)
        guard let token = prefix.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).last.map { String($0) },
              isAbbreviationShaped(token)
        else { return nil }
        return token
    }

    /// VisionKit can split the abbreviation and the number into separate
    /// items. A line that is only a 3-4 character abbreviation-shaped token
    /// is accepted, excluding card suffixes such as `EX` or `VMAX`.
    private func standaloneSetAbbreviation(in lines: [String]) -> String? {
        for line in lines {
            let token = line.uppercased()
            if (3 ... 4).contains(token.count), isAbbreviationShaped(token) {
                return token
            }
        }
        return nil
    }

    private func isAbbreviationShaped(_ token: String) -> Bool {
        let excluded: Set<String> = ["HP", "EX", "GX", "V", "VMAX", "VSTAR", "TAG", "TEAM"]
        guard (2 ... 5).contains(token.count), !excluded.contains(token) else { return false }
        let hasLetter = token.contains { $0.isLetter }
        let isAlphanumeric = token.allSatisfy { $0.isLetter || $0.isNumber }
        return hasLetter && isAlphanumeric
    }

    private func nameCandidates(in lines: [String]) -> [String] {
        var seen: Set<String> = []
        var candidates: [String] = []
        for line in lines {
            guard isPlausibleName(line) else { continue }
            let key = line.normalizedForSearch
            guard seen.insert(key).inserted else { continue }
            candidates.append(line)
            if candidates.count == 6 { break }
        }
        return candidates
    }

    private func isPlausibleName(_ line: String) -> Bool {
        guard !line.contains(where: { $0.isNumber }), !line.contains("/") else { return false }
        let letters = line.filter { $0.isLetter }
        guard letters.count >= 3 else { return false }
        let normalized = line.normalizedForSearch
        let boilerplate: Set<String> = [
            "pokemon", "trainer", "allenatore", "energy", "energia", "basic", "base",
            "stage", "fase", "supporter", "aiuto", "item", "strumento", "stadium", "stadio",
            "ability", "abilita", "weakness", "debolezza", "resistance", "resistenza",
            "retreat", "ritirata", "nintendo", "creatures", "game freak", "illus",
            "illustrator", "evolves from", "si evolve da", "hp"
        ]
        if boilerplate.contains(normalized) { return false }
        if normalized.hasPrefix("illus") || normalized.hasPrefix("evolves") { return false }
        if normalized.hasPrefix("si evolve") || normalized.contains("nintendo") { return false }
        return true
    }

    private func firstMatch(of pattern: String, in text: String) -> NSTextCheckingResult? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private func group(_ index: Int, of match: NSTextCheckingResult, in text: String) -> String? {
        guard index < match.numberOfRanges, match.range(at: index).location != NSNotFound else { return nil }
        return (text as NSString).substring(with: match.range(at: index))
    }
}
