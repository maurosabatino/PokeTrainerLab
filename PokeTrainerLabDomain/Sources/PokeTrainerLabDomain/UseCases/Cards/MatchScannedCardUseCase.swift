import Foundation

/// Precomputed, normalized projection of the catalog for scanner matching.
///
/// Built once when the scanner loads the catalog (off the main actor in
/// `CardScannerViewModel`) and reused for every recognition: names, set
/// codes and collector numbers are folded a single time here instead of
/// being re-normalized for every card on every OCR frame, and the buckets
/// below shrink each match to the handful of cards that can possibly
/// qualify instead of a full catalog scan (performance audit 2026-12-19).
public struct ScannedCardIndex: Sendable {
    struct Entry: Sendable {
        let card: PokemonCard
        /// Position in the source catalog; the final sort tiebreaker, so
        /// results keep the catalog order the full scan used to produce.
        let catalogIndex: Int
        let normalizedName: String
        let uppercasedSetAbbreviation: String
        let uppercasedSetCode: String
        let normalizedNumerator: String
        /// Nil when the printing has no denominator (promos): a scanned
        /// denominator can then never match it.
        let normalizedDenominator: String?
    }

    let entries: [Entry]
    /// Entry indices by normalized collector numerator (`025` and `25`
    /// share a bucket, `TG012` and `TG12` too).
    private let entryIndicesByNumerator: [String: [Int]]
    /// Entry indices by exact normalized name.
    private let entryIndicesByName: [String: [Int]]
    /// Entry indices by every proper prefix of the normalized name that
    /// ends at a space: a scanned `Charizard` must find `Charizard ex`.
    private let entryIndicesByNamePrefix: [String: [Int]]

    public var count: Int { entries.count }

    public init(catalog: [PokemonCard]) {
        var entries: [Entry] = []
        entries.reserveCapacity(catalog.count)
        var byNumerator: [String: [Int]] = [:]
        var byName: [String: [Int]] = [:]
        var byNamePrefix: [String: [Int]] = [:]
        for (catalogIndex, card) in catalog.enumerated() {
            let entry = Entry(
                card: card,
                catalogIndex: catalogIndex,
                normalizedName: card.name.normalizedForSearch,
                uppercasedSetAbbreviation: card.setAbbreviation.uppercased(),
                uppercasedSetCode: card.setCode.uppercased(),
                normalizedNumerator: Self.normalizedCollectorNumber(card.collectorNumber.numerator),
                normalizedDenominator: card.collectorNumber.denominator.isEmpty
                    ? nil
                    : Self.normalizedCollectorNumber(card.collectorNumber.denominator)
            )
            entries.append(entry)
            byNumerator[entry.normalizedNumerator, default: []].append(catalogIndex)
            byName[entry.normalizedName, default: []].append(catalogIndex)
            for prefix in Self.spaceTerminatedPrefixes(of: entry.normalizedName) {
                byNamePrefix[prefix, default: []].append(catalogIndex)
            }
        }
        self.entries = entries
        entryIndicesByNumerator = byNumerator
        entryIndicesByName = byName
        entryIndicesByNamePrefix = byNamePrefix
    }

    /// Entries that can possibly score for this reference, in catalog
    /// order. A reference with a collector number only ever matches cards
    /// carrying that number (set+number or number+name); without one, only
    /// a name relationship qualifies, so the other bucket is never read.
    func candidateEntries(
        reference: ScannedCardReference,
        normalizedNameCandidates: [String]
    ) -> [Entry] {
        var indices: Set<Int> = []
        if let numerator = reference.collectorNumerator {
            indices.formUnion(
                entryIndicesByNumerator[Self.normalizedCollectorNumber(numerator)] ?? []
            )
            if let setAbbreviation = reference.setAbbreviation {
                // Promo printings may store the prefix inside the numerator
                // (`SWSH262` in the catalog, `262` read next to `SWSH`).
                let combined = Self.normalizedCollectorNumber(setAbbreviation + numerator)
                indices.formUnion(entryIndicesByNumerator[combined] ?? [])
            }
        } else {
            for candidate in normalizedNameCandidates {
                indices.formUnion(entryIndicesByName[candidate] ?? [])
                indices.formUnion(entryIndicesByNamePrefix[candidate] ?? [])
                // The reverse prefix relationship: the card name is a
                // space-terminated prefix of the scanned line (`Charizard`
                // read from a `Charizard ex` line).
                for prefix in Self.spaceTerminatedPrefixes(of: candidate) {
                    indices.formUnion(entryIndicesByName[prefix] ?? [])
                }
            }
        }
        return indices.sorted().map { entries[$0] }
    }

    /// Every proper prefix of `text` that is immediately followed by a
    /// space, e.g. `charizard` and `charizard ex` for `charizard ex v`.
    static func spaceTerminatedPrefixes(of text: String) -> [String] {
        var prefixes: [String] = []
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == " ", index > text.startIndex {
                prefixes.append(String(text[..<index]))
            }
            index = text.index(after: index)
        }
        return prefixes
    }

    /// `TG012` and `TG12` are the same printed number; `025` and `25` too.
    static func normalizedCollectorNumber(_ raw: String) -> String {
        let upper = raw.uppercased()
        let letters = upper.prefix { $0.isLetter }
        let digits = upper.dropFirst(letters.count)
        guard !digits.isEmpty, digits.allSatisfy({ $0.isNumber }) else { return upper }
        let trimmed = digits.drop { $0 == "0" }
        return String(letters) + (trimmed.isEmpty ? "0" : String(trimmed))
    }
}

/// Resolves a `ScannedCardReference` against the local catalog. Pure and
/// deterministic: the same reference and catalog always propose the same
/// matches in the same order. A match is only a proposal — adding the card
/// to the collection or a deck always needs explicit user confirmation.
public struct MatchScannedCardUseCase: Sendable {
    public init() {}

    /// Convenience for one-off matches: builds a throwaway index, so
    /// repeated matching (the scanner) should build one
    /// `ScannedCardIndex` and call `execute(request:index:)` instead.
    public func execute(request: ScannedCardMatchRequest, catalog: [PokemonCard]) -> [ScannedCardMatch] {
        execute(request: request, index: ScannedCardIndex(catalog: catalog))
    }

    public func execute(request: ScannedCardMatchRequest, index: ScannedCardIndex) -> [ScannedCardMatch] {
        let reference = request.reference
        guard !reference.isEmpty else { return [] }
        // Fold the scanned side once, not once per catalog card.
        let normalizedCandidates = reference.nameCandidates.map(\.normalizedForSearch)
        let normalizedNumerator = reference.collectorNumerator
            .map(ScannedCardIndex.normalizedCollectorNumber)
        let normalizedCombinedNumerator: String? = if let setAbbreviation = reference.setAbbreviation,
                                                      let numerator = reference.collectorNumerator {
            ScannedCardIndex.normalizedCollectorNumber(setAbbreviation + numerator)
        } else {
            nil
        }
        let normalizedDenominator = reference.collectorDenominator
            .map(ScannedCardIndex.normalizedCollectorNumber)
        let scored = index.candidateEntries(
            reference: reference,
            normalizedNameCandidates: normalizedCandidates
        ).compactMap { entry in
            score(
                entry: entry,
                reference: reference,
                normalizedCandidates: normalizedCandidates,
                normalizedNumerator: normalizedNumerator,
                normalizedCombinedNumerator: normalizedCombinedNumerator,
                normalizedDenominator: normalizedDenominator
            )
        }
        let sorted = scored.sorted { lhs, rhs in
            if lhs.points != rhs.points { return lhs.points > rhs.points }
            let lhsPreferred = lhs.match.card.language == request.preferredLanguage
            let rhsPreferred = rhs.match.card.language == request.preferredLanguage
            if lhsPreferred != rhsPreferred { return lhsPreferred }
            if lhs.match.card.setAbbreviation != rhs.match.card.setAbbreviation {
                return lhs.match.card.setAbbreviation < rhs.match.card.setAbbreviation
            }
            let lhsNumber = lhs.match.card.collectorNumber.numeric ?? Int.max
            let rhsNumber = rhs.match.card.collectorNumber.numeric ?? Int.max
            if lhsNumber != rhsNumber { return lhsNumber < rhsNumber }
            if lhs.match.card.name != rhs.match.card.name {
                return lhs.match.card.name < rhs.match.card.name
            }
            return lhs.catalogIndex < rhs.catalogIndex
        }
        var seen: Set<String> = []
        var matches: [ScannedCardMatch] = []
        for entry in sorted where seen.insert(entry.match.id).inserted {
            matches.append(entry.match)
        }
        if let preferred = request.preferredLanguage,
           let best = matches.map(\.confidence).max() {
            let preferredBest = matches.filter { $0.card.language == preferred && $0.confidence == best }
            if !preferredBest.isEmpty {
                matches = matches.filter { $0.card.language == preferred || $0.confidence < best }
            }
        }
        return Array(matches.prefix(max(0, request.maximumMatches)))
    }

    /// Manual-search fallback: cards whose folded name contains the folded
    /// query (`chariz` finds `Charizard ex`). Reads the precomputed names
    /// from the index; the scan itself is the caller's to run off the main
    /// actor, like `execute(request:index:)`.
    public func substringMatches(
        for text: String,
        index: ScannedCardIndex,
        maximumMatches: Int = 12
    ) -> [ScannedCardMatch] {
        let needle = text.normalizedForSearch
        guard needle.count >= 2, maximumMatches > 0 else { return [] }
        return index.entries
            .filter { $0.normalizedName.contains(needle) }
            .sorted { lhs, rhs in
                if lhs.card.name != rhs.card.name { return lhs.card.name < rhs.card.name }
                return lhs.catalogIndex < rhs.catalogIndex
            }
            .prefix(maximumMatches)
            .map { ScannedCardMatch(card: $0.card, confidence: .nameOnly) }
    }

    private struct Scored {
        let match: ScannedCardMatch
        let points: Int
        let catalogIndex: Int
    }

    private func score(
        entry: ScannedCardIndex.Entry,
        reference: ScannedCardReference,
        normalizedCandidates: [String],
        normalizedNumerator: String?,
        normalizedCombinedNumerator: String?,
        normalizedDenominator: String?
    ) -> Scored? {
        let setMatches = reference.setAbbreviation.map { abbreviation in
            entry.uppercasedSetAbbreviation == abbreviation
                || entry.uppercasedSetCode == abbreviation
        } ?? false
        let numberMatches = normalizedNumerator.map { numerator in
            entry.normalizedNumerator == numerator
                || entry.normalizedNumerator == normalizedCombinedNumerator
        } ?? false
        let denominatorMatches = normalizedDenominator != nil
            && entry.normalizedDenominator == normalizedDenominator
        let namePoints = namePoints(
            normalizedCardName: entry.normalizedName,
            normalizedCandidates: normalizedCandidates
        )

        let confidence: ScannedCardMatch.Confidence
        if setMatches, numberMatches {
            confidence = namePoints > 0 ? .setNumberAndName : .setAndNumber
        } else if numberMatches, namePoints > 0 {
            confidence = .numberAndName
        } else if reference.collectorNumerator == nil, namePoints > 0 {
            confidence = .nameOnly
        } else {
            return nil
        }
        var points = confidence.rawValue * 100 + namePoints
        if denominatorMatches { points += 10 }
        return Scored(
            match: ScannedCardMatch(card: entry.card, confidence: confidence),
            points: points,
            catalogIndex: entry.catalogIndex
        )
    }

    /// Exact name beats a prefix relationship (`Charizard` read from a
    /// `Charizard ex` line, or the reverse). Substring matches inside a
    /// longer line are not evidence: attack text contains card names.
    private func namePoints(normalizedCardName: String, normalizedCandidates: [String]) -> Int {
        var best = 0
        for normalized in normalizedCandidates {
            if normalized == normalizedCardName {
                best = max(best, 30)
            } else if normalized.hasPrefix(normalizedCardName + " ")
                || normalizedCardName.hasPrefix(normalized + " ") {
                best = max(best, 15)
            }
        }
        return best
    }
}
