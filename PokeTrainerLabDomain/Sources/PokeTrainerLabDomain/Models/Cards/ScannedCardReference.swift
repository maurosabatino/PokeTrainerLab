import Foundation

/// What a camera scan (or a manually typed code) managed to read off a
/// physical card. Every field is optional because OCR is partial by nature:
/// a modern card prints `OBF 125/197`, an older one only `125/197`, and a
/// promo prints a code such as `SWSH262` with no denominator at all.
/// Nothing here identifies a card on its own — `MatchScannedCardUseCase`
/// resolves it against the local catalog and the user always confirms.
public struct ScannedCardReference: Sendable, Hashable {
    /// Printed set abbreviation, uppercased (e.g. `OBF`), when read.
    public let setAbbreviation: String?
    /// Collector-number numerator as printed, uppercased (e.g. `125`,
    /// `TG12`). Leading zeros are kept here; matching normalizes them.
    public let collectorNumerator: String?
    /// Collector-number denominator as printed (e.g. `197`), when present.
    public let collectorDenominator: String?
    /// Lines that could be the card name, in reading order, boilerplate
    /// already removed by the parser.
    public let nameCandidates: [String]
    /// The recognized lines verbatim, for diagnostics and manual fallback.
    public let rawLines: [String]

    public init(
        setAbbreviation: String? = nil,
        collectorNumerator: String? = nil,
        collectorDenominator: String? = nil,
        nameCandidates: [String] = [],
        rawLines: [String] = []
    ) {
        self.setAbbreviation = setAbbreviation
        self.collectorNumerator = collectorNumerator
        self.collectorDenominator = collectorDenominator
        self.nameCandidates = nameCandidates
        self.rawLines = rawLines
    }

    /// True when a set abbreviation and a collector number were both read:
    /// the strongest signal a scan can produce.
    public var hasSetAndNumber: Bool {
        setAbbreviation != nil && collectorNumerator != nil
    }

    public var isEmpty: Bool {
        setAbbreviation == nil && collectorNumerator == nil && nameCandidates.isEmpty
    }
}

/// One catalog card that a `ScannedCardReference` could mean, with the
/// strength of the evidence. Matches are proposals for user confirmation,
/// never an automatic add.
public struct ScannedCardMatch: Sendable, Hashable, Identifiable {
    public enum Confidence: Int, Sendable, Hashable, Comparable {
        /// Exact name only: every printing of that name qualifies.
        case nameOnly = 1
        /// Collector number plus a matching name, no set abbreviation.
        case numberAndName = 2
        /// Set abbreviation plus collector number.
        case setAndNumber = 3
        /// Set, number and name all agree.
        case setNumberAndName = 4

        public static func < (lhs: Confidence, rhs: Confidence) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public let card: PokemonCard
    public let confidence: Confidence

    public var id: String { "\(card.id)|\(card.language.identifier)" }

    public init(card: PokemonCard, confidence: Confidence) {
        self.card = card
        self.confidence = confidence
    }
}

/// Typed input for `MatchScannedCardUseCase`. The preferred language is the
/// profile's card language when known: the local catalog can hold the same
/// printing in several languages and the scan should propose that one first.
public struct ScannedCardMatchRequest: Sendable, Hashable {
    public let reference: ScannedCardReference
    public let preferredLanguage: CardLanguage?
    public let maximumMatches: Int

    public init(
        reference: ScannedCardReference,
        preferredLanguage: CardLanguage? = nil,
        maximumMatches: Int = 12
    ) {
        self.reference = reference
        self.preferredLanguage = preferredLanguage
        self.maximumMatches = maximumMatches
    }
}
