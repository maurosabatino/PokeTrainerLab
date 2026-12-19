import Foundation

/// Expansion search for the catalog Search screen: matches name,
/// abbreviation and set code with the same diacritics-folding normalization
/// card search uses. An empty query matches nothing — expansions appear
/// only when the user actually types.
public struct FilterCardSetsUseCase: Sendable {
    public init() {}

    public func execute(sets: [CardSet], query: String) -> [CardSet] {
        let normalizedQuery = query.normalizedForSearch
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else { return [] }
        return sets
            .filter { set in
                set.name.normalizedForSearch.contains(normalizedQuery)
                    || set.abbreviation.normalizedForSearch.contains(normalizedQuery)
                    || set.code.normalizedForSearch.contains(normalizedQuery)
            }
            .sorted { ($0.sortOrder, $0.name) > ($1.sortOrder, $1.name) }
    }
}
