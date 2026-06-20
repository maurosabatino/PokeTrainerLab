import Foundation
import PokeTrainerLabDomain

/// Decides whether a freshly-fetched entity should be re-persisted. Default
/// implementation compares structural identity: if upstream hasn't changed
/// shape, skip the write to keep sync runs cheap.
public protocol SyncDeltaStrategy: Sendable {
    func shouldUpsertSeries(_ candidate: Series, existing: Series?) -> Bool
    func shouldUpsertSet(_ candidate: CardSet, existing: CardSet?) -> Bool
    func shouldUpsertCard(_ candidate: PokemonCard, existing: PokemonCard?) -> Bool
}

/// Cheap-and-correct default: skip only if the candidate is byte-identical to
/// the stored version. All Domain types are `Hashable` so `existing == candidate`
/// is exact. Sources can subclass to add looser rules (e.g. ignore image URL churn).
public struct HashEqualityDeltaStrategy: SyncDeltaStrategy {
    public init() {}

    public func shouldUpsertSeries(_ candidate: Series, existing: Series?) -> Bool {
        guard let existing else { return true }
        return existing != candidate
    }

    public func shouldUpsertSet(_ candidate: CardSet, existing: CardSet?) -> Bool {
        guard let existing else { return true }
        return existing != candidate
    }

    public func shouldUpsertCard(_ candidate: PokemonCard, existing: PokemonCard?) -> Bool {
        guard let existing else { return true }
        return existing != candidate
    }
}
