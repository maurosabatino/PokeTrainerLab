import Foundation

/// One card line of a published list from the meta sample (Limitless
/// standings decklists). Names are the public English card names.
public struct MetaListEntry: Sendable, Hashable {
    public let cardName: String
    public let section: DeckSection
    public let quantity: Int

    public init(cardName: String, section: DeckSection, quantity: Int) {
        self.cardName = cardName
        self.section = section
        self.quantity = quantity
    }
}

/// One published list in the sample, labelled with its archetype.
public struct MetaPublishedList: Sendable, Hashable {
    public let archetypeName: String
    public let entries: [MetaListEntry]

    public init(archetypeName: String, entries: [MetaListEntry]) {
        self.archetypeName = archetypeName
        self.entries = entries
    }
}

/// Declared provenance of a meta sample. Every diff carries this so the
/// UI can state format, window, event count and sample size next to the
/// numbers — a diff without its sample is not shown.
public struct MetaSampleDescriptor: Sendable, Hashable {
    public let format: DeckFormat
    public let windowStart: Date
    public let windowEnd: Date
    public let eventCount: Int
    /// Players in the sampled events (all archetypes), for context.
    public let sampledPlayers: Int

    public init(
        format: DeckFormat, windowStart: Date, windowEnd: Date,
        eventCount: Int, sampledPlayers: Int
    ) {
        self.format = format
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.eventCount = eventCount
        self.sampledPlayers = sampledPlayers
    }
}

/// How one card sits between the variant under test and the field.
/// Descriptive only: `fieldOnly` is not "missing" and `variantOnly` is
/// not "wrong" — tech choices look exactly like that.
public enum MetaDiffClassification: String, Sendable, Hashable {
    case shared
    case fieldOnly
    case variantOnly
}

public struct MetaDiffRow: Sendable, Hashable, Identifiable {
    public let cardName: String
    public let section: DeckSection
    /// Copies in the variant under test (0 when the field plays it and
    /// the variant does not).
    public let variantQuantity: Int
    /// Published lists of the archetype that include the card.
    public let listsIncluding: Int
    /// Published lists of the archetype in the sample (the denominator).
    public let sampleLists: Int
    /// Copy counts observed in the field, among lists including the card.
    public let fieldMinCopies: Int?
    public let fieldMaxCopies: Int?
    public let fieldAverageCopies: Double?

    public init(
        cardName: String, section: DeckSection, variantQuantity: Int,
        listsIncluding: Int, sampleLists: Int,
        fieldMinCopies: Int?, fieldMaxCopies: Int?, fieldAverageCopies: Double?
    ) {
        self.cardName = cardName
        self.section = section
        self.variantQuantity = variantQuantity
        self.listsIncluding = listsIncluding
        self.sampleLists = sampleLists
        self.fieldMinCopies = fieldMinCopies
        self.fieldMaxCopies = fieldMaxCopies
        self.fieldAverageCopies = fieldAverageCopies
    }

    public var id: String { "\(section.rawValue)|\(cardName.normalizedForSearch)" }

    public var inclusionRate: Double {
        sampleLists > 0 ? Double(listsIncluding) / Double(sampleLists) : 0
    }

    public var classification: MetaDiffClassification {
        if variantQuantity > 0 && listsIncluding > 0 { return .shared }
        return variantQuantity > 0 ? .variantOnly : .fieldOnly
    }
}

/// Result of comparing one variant with the published lists of one
/// archetype. `excludedLists` counts sample lists that could not be used
/// (other archetype, or no decklist published) so coverage is declared.
public struct MetaDeckDiff: Sendable, Hashable {
    public let archetypeName: String
    public let descriptor: MetaSampleDescriptor
    public let sampleLists: Int
    public let excludedLists: Int
    public let rows: [MetaDiffRow]

    public init(
        archetypeName: String, descriptor: MetaSampleDescriptor,
        sampleLists: Int, excludedLists: Int, rows: [MetaDiffRow]
    ) {
        self.archetypeName = archetypeName
        self.descriptor = descriptor
        self.sampleLists = sampleLists
        self.excludedLists = excludedLists
        self.rows = rows
    }

    /// Below this many published lists, inclusion rates are indicative.
    public var isSmallSample: Bool { sampleLists < 10 }

    public func rows(classification: MetaDiffClassification) -> [MetaDiffRow] {
        rows.filter { $0.classification == classification }
    }
}
