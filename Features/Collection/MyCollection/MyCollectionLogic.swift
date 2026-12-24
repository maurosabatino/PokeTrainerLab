import Foundation
import PokeTrainerLabDomain

/// Pure pipeline for "La mia collezione": owned entries in, display
/// items out. No repository, no SwiftUI — the view model feeds it the
/// batch-loaded ownership + summary projection and the tests exercise
/// search, filters, grouping, sorting and pagination directly.
///
/// Performance contract: the input is only what the user owns (never
/// the whole catalog), folded search fields are computed once per
/// entry, and the view renders a paginated prefix of the result in a
/// lazy grid/stack.

/// One owned printing in one copy language. The same variant owned in
/// two languages is two entries (different artwork/name rows), while
/// foil variants of one printing are separate entries that the
/// grouped presentation folds back together.
struct MyCollectionEntry: Identifiable, Hashable, Sendable {
    let summary: CardSummary
    let copies: Int
    /// Last ownership write (`CardOwnership.updatedAt`): the closest
    /// stored signal to "when it entered the collection". Nil for
    /// legacy rows that were never stamped.
    let updatedAt: Date?
    /// Cached Cardmarket EUR price; nil/zero from the source is
    /// already normalized to nil by the caller, never shown as 0,00.
    let priceEUR: Double?

    private let foldedFields: [String]

    var id: String { "\(summary.id)|\(summary.language.identifier)" }
    var variantID: String { summary.id }

    init(summary: CardSummary, copies: Int, updatedAt: Date?, priceEUR: Double?) {
        self.summary = summary
        self.copies = max(0, copies)
        self.updatedAt = updatedAt
        self.priceEUR = priceEUR.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        foldedFields = [
            summary.name,
            summary.collectorNumber.full,
            summary.collectorNumber.numerator,
            summary.illustrator ?? "",
            summary.setAbbreviation,
            summary.setCode
        ].map(\.normalizedForSearch)
    }

    /// Every whitespace-separated token must match at least one field
    /// (name, collector number, illustrator, set), so "gengar 154"
    /// and "5ban gengar" both narrow instead of widening.
    func matches(query: String) -> Bool {
        matches(tokens: Self.searchTokens(query))
    }

    static func searchTokens(_ query: String) -> [String] {
        query.normalizedForSearch.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    func matches(tokens: [String]) -> Bool {
        tokens.allSatisfy { token in
            foldedFields.contains { $0.contains(token) }
        }
    }

    static func == (lhs: MyCollectionEntry, rhs: MyCollectionEntry) -> Bool {
        lhs.summary == rhs.summary && lhs.copies == rhs.copies
            && lhs.updatedAt == rhs.updatedAt && lhs.priceEUR == rhs.priceEUR
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(summary)
        hasher.combine(copies)
        hasher.combine(updatedAt)
        hasher.combine(priceEUR)
    }
}

enum MyCollectionGrouping: CaseIterable, Sendable {
    /// Foil/finish variants of one printing fold into one tile.
    case grouped
    /// Every owned variant is its own tile.
    case separate
}

enum MyCollectionSort: CaseIterable, Sendable {
    case price
    case dateAdded
    case set
    case name

    /// Direction a sort starts in when first picked: most valuable
    /// and most recent first, set and name alphabetical.
    var defaultAscending: Bool {
        switch self {
        case .price, .dateAdded: false
        case .set, .name: true
        }
    }
}

enum MyCollectionFinishFilter: CaseIterable, Sendable {
    case all
    case regular
    case foil
    case reverse
}

enum MyCollectionCopiesFilter: CaseIterable, Sendable {
    case all
    case single
    case multiple
    case playset
}

enum MyCollectionPriceFilter: CaseIterable, Sendable {
    case all
    case priced
    case unpriced
    case under10
    case from10To50
    case over50

    func matches(priceEUR: Double?) -> Bool {
        switch self {
        case .all: true
        case .priced: priceEUR != nil
        case .unpriced: priceEUR == nil
        case .under10: priceEUR.map { $0 < 10 } ?? false
        case .from10To50: priceEUR.map { $0 >= 10 && $0 <= 50 } ?? false
        case .over50: priceEUR.map { $0 > 50 } ?? false
        }
    }
}

struct MyCollectionFilters: Equatable, Sendable {
    var setCode: String?
    var rarity: String?
    var cardType: CardType?
    var language: CardLanguage?
    var finish: MyCollectionFinishFilter = .all
    var copies: MyCollectionCopiesFilter = .all
    var price: MyCollectionPriceFilter = .all

    var activeCount: Int {
        var count = 0
        if setCode != nil { count += 1 }
        if rarity != nil { count += 1 }
        if cardType != nil { count += 1 }
        if language != nil { count += 1 }
        if finish != .all { count += 1 }
        if copies != .all { count += 1 }
        if price != .all { count += 1 }
        return count
    }

    func matches(_ entry: MyCollectionEntry) -> Bool {
        let summary = entry.summary
        if let setCode, summary.setCode != setCode { return false }
        if let rarity, summary.rarity?.designation != rarity { return false }
        if let cardType, summary.cardType != cardType { return false }
        if let language, summary.language != language { return false }
        switch finish {
        case .all: break
        case .regular: if summary.foil != nil { return false }
        case .foil: if summary.foil == nil { return false }
        case .reverse: if summary.foil?.isReverse != true { return false }
        }
        switch copies {
        case .all: break
        case .single: if entry.copies != 1 { return false }
        case .multiple: if entry.copies < 2 { return false }
        case .playset: if entry.copies < 4 { return false }
        }
        return price.matches(priceEUR: entry.priceEUR)
    }
}

/// One tile/row: a single entry when variants are separate, or every
/// finish variant of one printing when grouped.
struct MyCollectionDisplayItem: Identifiable, Hashable, Sendable {
    let entries: [MyCollectionEntry]
    let representative: MyCollectionEntry
    let id: String
    let totalCopies: Int
    let priceEUR: Double?
    let updatedAt: Date?
    let sortName: String
    var variantCount: Int { entries.count }

    init(entries: [MyCollectionEntry]) {
        self.entries = entries
        let first = entries.min { lhs, rhs in
            let lhsPriority = lhs.summary.foil?.sortPriority ?? 0
            let rhsPriority = rhs.summary.foil?.sortPriority ?? 0
            if lhsPriority != rhsPriority { return lhsPriority < rhsPriority }
            return lhs.id < rhs.id
        } ?? entries[0]
        representative = first
        id = entries.count == 1 ? first.id : "group|\(first.id)"
        totalCopies = entries.reduce(0) { $0 + $1.copies }
        priceEUR = entries.compactMap(\.priceEUR).max()
        updatedAt = entries.compactMap(\.updatedAt).max()
        sortName = first.summary.name.normalizedForSearch
    }

    var estimatedValueEUR: Double {
        entries.reduce(0) { $0 + ($1.priceEUR ?? 0) * Double($1.copies) }
    }
}

enum MyCollectionLogic {
    /// Tiles rendered per page; the view asks for the next page when
    /// the last visible tile appears, so a huge collection never
    /// builds thousands of artwork views up front.
    static let pageSize = 60

    /// Joins ownership rows to their summaries. Summaries arrive as
    /// one batch per chunk of variant IDs (any language); each owned
    /// copy language picks its own summary row when the catalog has
    /// it, else the preferred-language row, else any row. Ownership
    /// rows whose printing is not in the catalog are skipped (they
    /// have no artwork/name to show) and counted by the caller via
    /// the entry total. Prices are keyed `variantID|language` with a
    /// plain `variantID` fallback.
    static func buildEntries(
        ownerships: [CardOwnership],
        summaries: [CardSummary],
        priceEURByKey: [String: Double],
        preferredLanguage: CardLanguage
    ) -> [MyCollectionEntry] {
        var summariesByID: [String: [CardSummary]] = [:]
        for summary in summaries {
            summariesByID[summary.id, default: []].append(summary)
        }

        func summary(for variantID: String, language: CardLanguage) -> CardSummary? {
            guard let candidates = summariesByID[variantID], !candidates.isEmpty else {
                return nil
            }
            if let exact = candidates.first(where: { $0.language == language }) {
                return exact
            }
            if let preferred = candidates.first(where: { $0.language == preferredLanguage }) {
                return preferred
            }
            if let english = candidates.first(where: { $0.language == .english }) {
                return english
            }
            return candidates.sorted { $0.language < $1.language }.first
        }

        func price(variantID: String, language: CardLanguage) -> Double? {
            priceEURByKey["\(variantID)|\(language.identifier)"]
                ?? priceEURByKey[variantID]
        }

        var merged: [String: MyCollectionEntry] = [:]
        var order: [String] = []
        func append(_ entry: MyCollectionEntry) {
            guard entry.copies > 0 else { return }
            if let existing = merged[entry.id] {
                merged[entry.id] = MyCollectionEntry(
                    summary: existing.summary,
                    copies: existing.copies + entry.copies,
                    updatedAt: [existing.updatedAt, entry.updatedAt]
                        .compactMap { $0 }.max(),
                    priceEUR: existing.priceEUR ?? entry.priceEUR
                )
            } else {
                merged[entry.id] = entry
                order.append(entry.id)
            }
        }

        for ownership in ownerships where ownership.copiesCount > 0 {
            if ownership.copiesByLanguage.isEmpty {
                guard let summary = summary(
                    for: ownership.variantID, language: preferredLanguage
                ) else { continue }
                append(MyCollectionEntry(
                    summary: summary,
                    copies: ownership.copiesCount,
                    updatedAt: ownership.updatedAt,
                    priceEUR: price(
                        variantID: ownership.variantID, language: summary.language
                    )
                ))
            } else {
                for (identifier, copies) in ownership.copiesByLanguage where copies > 0 {
                    let language = CardLanguage(identifier: identifier)
                    guard let summary = summary(
                        for: ownership.variantID, language: language
                    ) else { continue }
                    append(MyCollectionEntry(
                        summary: summary,
                        copies: copies,
                        updatedAt: ownership.updatedAt,
                        priceEUR: price(
                            variantID: ownership.variantID, language: summary.language
                        )
                    ))
                }
            }
        }
        return order.compactMap { merged[$0] }
    }

    /// Search + filters first, then grouping (so a grouped tile's
    /// copies/variants reflect only the variants that pass), then a
    /// deterministic sort with name/set/number tie-breaks.
    static func displayItems(
        entries: [MyCollectionEntry],
        query: String,
        filters: MyCollectionFilters,
        grouping: MyCollectionGrouping,
        sort: MyCollectionSort,
        ascending: Bool
    ) -> [MyCollectionDisplayItem] {
        (try? computeDisplayItems(
            entries: entries, query: query, filters: filters, grouping: grouping,
            sort: sort, ascending: ascending, checkCancellation: {}
        )) ?? []
    }

    static func computeDisplayItems(
        entries: [MyCollectionEntry], query: String, filters: MyCollectionFilters,
        grouping: MyCollectionGrouping, sort: MyCollectionSort, ascending: Bool,
        checkCancellation: () throws -> Void
    ) throws -> [MyCollectionDisplayItem] {
        let tokens = MyCollectionEntry.searchTokens(query)
        var filtered: [MyCollectionEntry] = []
        for (index, entry) in entries.enumerated() {
            if index.isMultiple(of: 128) { try checkCancellation() }
            if entry.matches(tokens: tokens) && filters.matches(entry) { filtered.append(entry) }
        }
        let items: [MyCollectionDisplayItem]
        switch grouping {
        case .separate:
            items = try filtered.enumerated().map { index, entry in
                if index.isMultiple(of: 128) { try checkCancellation() }
                return MyCollectionDisplayItem(entries: [entry])
            }
        case .grouped:
            var groups: [String: [MyCollectionEntry]] = [:]
            var order: [String] = []
            for (index, entry) in filtered.enumerated() {
                if index.isMultiple(of: 128) { try checkCancellation() }
                let summary = entry.summary
                let key = [
                    summary.language.identifier,
                    summary.setCode,
                    summary.collectorNumber.full,
                    summary.name.normalizedForSearch
                ].joined(separator: "|")
                if groups[key] == nil { order.append(key) }
                groups[key, default: []].append(entry)
            }
            items = try order.enumerated().compactMap { index, key in
                if index.isMultiple(of: 128) { try checkCancellation() }
                return groups[key].map { MyCollectionDisplayItem(entries: $0) }
            }
        }
        var comparisons = 0
        return try items.sorted { lhs, rhs in
            comparisons += 1
            if comparisons.isMultiple(of: 128) { try checkCancellation() }
            return isOrderedBefore(lhs, rhs, sort: sort, ascending: ascending)
        }
    }

    static func page(
        items: [MyCollectionDisplayItem], visibleCount: Int
    ) -> [MyCollectionDisplayItem] {
        Array(items.prefix(max(0, visibleCount)))
    }

    // MARK: - Sorting

    private static func isOrderedBefore(
        _ lhs: MyCollectionDisplayItem,
        _ rhs: MyCollectionDisplayItem,
        sort: MyCollectionSort,
        ascending: Bool
    ) -> Bool {
        switch sort {
        case .price:
            if let order = optionalOrder(lhs.priceEUR, rhs.priceEUR, ascending: ascending) {
                return order
            }
        case .dateAdded:
            if let order = optionalOrder(lhs.updatedAt, rhs.updatedAt, ascending: ascending) {
                return order
            }
        case .set:
            let order = setOrder(lhs, rhs)
            if order != 0 { return ascending ? order < 0 : order > 0 }
        case .name:
            let order = nameOrder(lhs, rhs)
            if order != 0 { return ascending ? order < 0 : order > 0 }
        }
        return tieBreak(lhs, rhs)
    }

    /// Missing values always sort last, in both directions: an
    /// unpriced card is not "cheapest" and an unstamped legacy row
    /// is not "oldest".
    private static func optionalOrder<T: Comparable>(
        _ lhs: T?, _ rhs: T?, ascending: Bool
    ) -> Bool? {
        switch (lhs, rhs) {
        case (nil, nil): nil
        case (nil, _): false
        case (_, nil): true
        case let (lhs?, rhs?):
            lhs == rhs ? nil : (ascending ? lhs < rhs : lhs > rhs)
        }
    }

    private static func setOrder(
        _ lhs: MyCollectionDisplayItem, _ rhs: MyCollectionDisplayItem
    ) -> Int {
        let lhsSummary = lhs.representative.summary
        let rhsSummary = rhs.representative.summary
        let lhsSet = lhsSummary.setAbbreviation.isEmpty
            ? lhsSummary.setCode : lhsSummary.setAbbreviation
        let rhsSet = rhsSummary.setAbbreviation.isEmpty
            ? rhsSummary.setCode : rhsSummary.setAbbreviation
        if lhsSet != rhsSet { return lhsSet < rhsSet ? -1 : 1 }
        let lhsNumber = lhsSummary.collectorNumber.numeric
        let rhsNumber = rhsSummary.collectorNumber.numeric
        if lhsNumber != rhsNumber {
            guard let lhsNumber else { return 1 }
            guard let rhsNumber else { return -1 }
            return lhsNumber < rhsNumber ? -1 : 1
        }
        let lhsFull = lhsSummary.collectorNumber.full
        let rhsFull = rhsSummary.collectorNumber.full
        if lhsFull != rhsFull { return lhsFull < rhsFull ? -1 : 1 }
        return 0
    }

    private static func nameOrder(
        _ lhs: MyCollectionDisplayItem, _ rhs: MyCollectionDisplayItem
    ) -> Int {
        let lhsName = lhs.sortName
        let rhsName = rhs.sortName
        if lhsName != rhsName { return lhsName < rhsName ? -1 : 1 }
        return 0
    }

    private static func tieBreak(
        _ lhs: MyCollectionDisplayItem, _ rhs: MyCollectionDisplayItem
    ) -> Bool {
        let name = nameOrder(lhs, rhs)
        if name != 0 { return name < 0 }
        let set = setOrder(lhs, rhs)
        if set != 0 { return set < 0 }
        return lhs.id < rhs.id
    }
}
