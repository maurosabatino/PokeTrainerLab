import Foundation

/// Expansion search for the catalog Search screen: matches name,
/// abbreviation and set code with the same diacritics-folding normalization
/// card search uses. An empty query matches nothing — expansions appear
/// only when the user actually types.
///
/// Repeated queries (one per keystroke) should reuse an `Index`: it folds
/// every searchable field and sorts once, so a query is a plain substring
/// scan with no per-set normalization on the caller's actor. The capped
/// variant also counts every match, so the UI can declare the truncation
/// instead of silently dropping expansions.
public struct FilterCardSetsUseCase: Sendable {
    public init() {}

    /// Pre-folded, pre-sorted expansion entries. Build once when the
    /// catalog loads (off the main actor), then query per keystroke.
    public struct Index: Sendable {
        struct Entry: Sendable {
            let set: CardSet
            let foldedName: String
            let foldedAbbreviation: String
            let foldedCode: String
        }

        let entries: [Entry]

        public init(sets: [CardSet]) {
            entries = sets
                .sorted { ($0.sortOrder, $0.name) > ($1.sortOrder, $1.name) }
                .map { set in
                    Entry(
                        set: set,
                        foldedName: set.name.normalizedForSearch,
                        foldedAbbreviation: set.abbreviation.normalizedForSearch,
                        foldedCode: set.code.normalizedForSearch
                    )
                }
        }
    }

    public struct Output: Sendable, Equatable {
        public let sets: [CardSet]
        public let totalCount: Int

        public var isTruncated: Bool { totalCount > sets.count }

        public init(sets: [CardSet], totalCount: Int) {
            self.sets = sets
            self.totalCount = totalCount
        }
    }

    /// Capped query over a pre-built index. Returns `nil` when the
    /// calling task is cancelled mid-scan, so a superseded keystroke
    /// never publishes partial results.
    public func execute(index: Index, query: String, limit: Int, groupFamilies: Bool = false) -> Output? {
        let normalizedQuery = query.normalizedForSearch
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else { return Output(sets: [], totalCount: 0) }
        let cap = max(0, limit)
        var matched: [CardSet] = []
        matched.reserveCapacity(min(cap, index.entries.count))
        var totalCount = 0
        for (offset, entry) in index.entries.enumerated() {
            if offset % 128 == 0, Task.isCancelled { return nil }
            guard entry.foldedName.contains(normalizedQuery)
                || entry.foldedAbbreviation.contains(normalizedQuery)
                || entry.foldedCode.contains(normalizedQuery)
            else { continue }
            totalCount += 1
            if groupFamilies || matched.count < cap { matched.append(entry.set) }
        }
        if groupFamilies {
            // This index contains only expansion records, not card rows.
            // Collapse before applying the cap so both count and results
            // describe the same logical expansion catalogue.
            let groups = ExpansionSectionFamily.collapse(matched)
            return Output(sets: Array(groups.prefix(cap)), totalCount: groups.count)
        }
        return Output(sets: matched, totalCount: totalCount)
    }

    /// One-shot convenience for callers without a stored index; builds
    /// (and folds) on every call, so keystroke paths must not use it.
    public func execute(sets: [CardSet], query: String) -> [CardSet] {
        execute(index: Index(sets: sets), query: query, limit: .max)?.sets ?? []
    }
}
