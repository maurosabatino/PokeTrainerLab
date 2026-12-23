import Foundation

/// A publisher expansion with separately numbered catalogue subsets.
/// This is a presentation relationship, not an alias for card identifiers,
/// legality, marketplace products, ownership or sync checkpoints.
public enum ExpansionSectionFamily {
    private static let mainCode = "30th"
    private static let classicCode = "30th-c"

    public static func isMember(_ set: CardSet) -> Bool {
        set.code == mainCode || set.code == classicCode
    }

    /// Keep unavailable subsets separate rather than inventing empty sections.
    public static func sections(for set: CardSet, available: [CardSet]) -> [CardSet] {
        guard isMember(set) else { return [set] }
        let sameLanguage = available.filter { $0.language == set.language && $0.seriesID == set.seriesID }
        guard let main = sameLanguage.first(where: { $0.code == mainCode }),
              let classic = sameLanguage.first(where: { $0.code == classicCode }) else { return [set] }
        return [main, classic]
    }

    /// If both sections match a query, offer one expansion result. If
    /// only Classic matches, keep it as the initial section to open.
    public static func collapse(_ sets: [CardSet]) -> [CardSet] {
        sets.filter { set in
            guard set.code == classicCode else { return true }
            return !sets.contains { $0.code == mainCode && $0.language == set.language && $0.seriesID == set.seriesID }
        }
    }

    public static func isClassicSection(_ set: CardSet) -> Bool {
        set.code == classicCode
    }
}
