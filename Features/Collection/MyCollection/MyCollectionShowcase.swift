import Foundation
import PokeTrainerLabDomain

/// A small presentation snapshot derived from local ownership, independent
/// of the user’s list sorting, grouping, filters and display theme.
struct MyCollectionShowcase: Sendable {
    struct SetKey: Hashable, Sendable {
        let code: String
        let language: CardLanguage

        init(code: String, language: CardLanguage) {
            self.code = code
            self.language = language
        }

        init(_ summary: CardSummary) {
            self.init(code: summary.setCode, language: summary.language)
        }
    }

    struct SetProgress: Identifiable, Sendable {
        let set: CardSet
        let owned: Int
        let total: Int

        var id: String { self.set.id }
        var fraction: Double { Double(owned) / Double(total) }
        var missing: Int { total - owned }
    }

    let featured: MyCollectionEntry?
    let recent: [MyCollectionEntry]
    private let ownedBySet: [SetKey: Int]

    var languages: Set<CardLanguage> { Set(ownedBySet.keys.map(\.language)) }

    init(entries: [MyCollectionEntry] = []) {
        var ownedSlots: [SetKey: Set<CollectionSlotIdentity>] = [:]
        var latestByPrinting: [SetKey: [CollectionSlotIdentity: MyCollectionEntry]] = [:]
        for entry in entries where entry.copies > 0 {
            let card = entry.summary
            let key = SetKey(card)
            let slot = CollectionSlotIdentity(
                setCode: card.setCode,
                collectorNumber: card.collectorNumber.full,
                functionalCardID: card.identity.functionalCardID
            )
            ownedSlots[key, default: []].insert(slot)
            if let previous = latestByPrinting[key]?[slot], !Self.newer(entry, than: previous) {
                continue
            }
            latestByPrinting[key, default: [:]][slot] = entry
        }
        let printings = latestByPrinting.values.flatMap { $0.values }.sorted(by: Self.newer)
        let feature = printings.first { $0.summary.images.front != nil } ?? printings.first
        featured = feature
        // Legacy copies without a timestamp are not presented as recent.
        recent = Array(printings.lazy.filter { $0.updatedAt != nil && $0.id != feature?.id }.prefix(5))
        ownedBySet = ownedSlots.mapValues(\.count)
    }

    func progress(in sets: [CardSet]) -> (featured: SetProgress?, nearComplete: [SetProgress]) {
        let featuredKey = featured.map { SetKey($0.summary) }
        var highlight: SetProgress?
        var candidates: [SetProgress] = []
        for set in sets {
            let key = SetKey(code: set.code, language: set.language)
            let total = set.expectedCardCount
            guard total > 0, let owned = ownedBySet[key], owned <= total else { continue }
            let progress = SetProgress(set: set, owned: owned, total: total)
            if key == featuredKey { highlight = progress }
            if progress.missing > 0, progress.fraction >= 0.75 { candidates.append(progress) }
        }
        candidates.sort {
            if $0.fraction != $1.fraction { return $0.fraction > $1.fraction }
            if $0.missing != $1.missing { return $0.missing < $1.missing }
            return $0.id < $1.id
        }
        return (highlight, Array(candidates.prefix(3)))
    }

    private static func newer(_ lhs: MyCollectionEntry, than rhs: MyCollectionEntry) -> Bool {
        let left = lhs.updatedAt ?? .distantPast
        let right = rhs.updatedAt ?? .distantPast
        if left != right { return left > right }
        if (lhs.summary.images.front != nil) != (rhs.summary.images.front != nil) {
            return lhs.summary.images.front != nil
        }
        return lhs.id < rhs.id
    }
}
