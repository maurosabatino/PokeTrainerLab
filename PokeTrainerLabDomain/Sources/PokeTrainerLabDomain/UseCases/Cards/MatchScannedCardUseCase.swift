import Foundation

/// Resolves a `ScannedCardReference` against the local catalog. Pure and
/// deterministic: the same reference and catalog always propose the same
/// matches in the same order. A match is only a proposal — adding the card
/// to the collection or a deck always needs explicit user confirmation.
public struct MatchScannedCardUseCase: Sendable {
    public init() {}

    public func execute(request: ScannedCardMatchRequest, catalog: [PokemonCard]) -> [ScannedCardMatch] {
        let reference = request.reference
        guard !reference.isEmpty else { return [] }
        let scored = catalog.compactMap { card in score(card: card, reference: reference) }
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
            return lhs.match.card.name < rhs.match.card.name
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

    private struct Scored {
        let match: ScannedCardMatch
        let points: Int
    }

    private func score(card: PokemonCard, reference: ScannedCardReference) -> Scored? {
        let setMatches = reference.setAbbreviation.map { abbreviation in
            card.setAbbreviation.uppercased() == abbreviation || card.setCode.uppercased() == abbreviation
        } ?? false
        let numberMatches = reference.collectorNumerator.map { numerator in
            self.numberMatches(card: card, numerator: numerator, setAbbreviation: reference.setAbbreviation)
        } ?? false
        let denominatorMatches = denominatorMatches(card: card, reference: reference)
        let namePoints = namePoints(card: card, candidates: reference.nameCandidates)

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
        return Scored(match: ScannedCardMatch(card: card, confidence: confidence), points: points)
    }

    /// Collector numerators compare without leading zeros (`025` == `25`)
    /// and promo printings may store the prefix inside the numerator
    /// (`SWSH262` in the catalog, `262` read next to the `SWSH` set code).
    private func numberMatches(card: PokemonCard, numerator: String, setAbbreviation: String?) -> Bool {
        let scanned = normalizedNumber(numerator)
        let catalog = normalizedNumber(card.collectorNumber.numerator)
        if scanned == catalog { return true }
        guard let setAbbreviation else { return false }
        return normalizedNumber(setAbbreviation + numerator) == catalog
    }

    private func denominatorMatches(card: PokemonCard, reference: ScannedCardReference) -> Bool {
        guard let scanned = reference.collectorDenominator, !card.collectorNumber.denominator.isEmpty else {
            return false
        }
        return normalizedNumber(scanned) == normalizedNumber(card.collectorNumber.denominator)
    }

    /// `TG012` and `TG12` are the same printed number; `025` and `25` too.
    private func normalizedNumber(_ raw: String) -> String {
        let upper = raw.uppercased()
        let letters = upper.prefix { $0.isLetter }
        let digits = upper.dropFirst(letters.count)
        guard !digits.isEmpty, digits.allSatisfy({ $0.isNumber }) else { return upper }
        let trimmed = digits.drop { $0 == "0" }
        return String(letters) + (trimmed.isEmpty ? "0" : String(trimmed))
    }

    /// Exact name beats a prefix relationship (`Charizard` read from a
    /// `Charizard ex` line, or the reverse). Substring matches inside a
    /// longer line are not evidence: attack text contains card names.
    private func namePoints(card: PokemonCard, candidates: [String]) -> Int {
        let cardName = card.name.normalizedForSearch
        var best = 0
        for candidate in candidates {
            let normalized = candidate.normalizedForSearch
            if normalized == cardName {
                best = max(best, 30)
            } else if normalized.hasPrefix(cardName + " ") || cardName.hasPrefix(normalized + " ") {
                best = max(best, 15)
            }
        }
        return best
    }
}
