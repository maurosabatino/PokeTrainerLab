import Foundation
import PokeTrainerLabDomain

/// Testing-lab local storage (v1.2): gauntlet targets and opt-in saved
/// game reviews as JSON blobs in UserDefaults, same pattern as the price
/// watchlist. Local only, no account, no database migration. Reviews are
/// capped so a kept answer cannot grow storage without bound.
struct UserDefaultsTestingLabRepository: GauntletRepository, GameReviewRepository {
    static let gauntletKey = "testingLab.gauntlet.v1"
    static let reviewsKey = "testingLab.gameReviews.v1"
    static let maxSavedReviews = 50
    static let maxReviewCharacters = 20_000

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - GauntletRepository

    func targets(deckID: Deck.ID) async throws -> [GauntletTarget] {
        try allTargets()
            .filter { $0.deckID == deckID }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func save(_ target: GauntletTarget) async throws {
        var targets = try allTargets()
        // One target per archetype per deck: re-curating replaces.
        targets.removeAll {
            $0.id == target.id
                || ($0.deckID == target.deckID
                    && $0.normalizedArchetype == target.normalizedArchetype)
        }
        targets.append(target.sanitized)
        try store(targets, key: Self.gauntletKey)
    }

    func deleteTarget(id: GauntletTarget.ID) async throws {
        var targets = try allTargets()
        targets.removeAll { $0.id == id }
        try store(targets, key: Self.gauntletKey)
    }

    // MARK: - GameReviewRepository

    func review(matchID: MatchRecord.ID) async throws -> SavedGameReview? {
        try allReviews().first { $0.matchID == matchID }
    }

    func save(_ review: SavedGameReview) async throws {
        var reviews = try allReviews()
        reviews.removeAll { $0.matchID == review.matchID }
        reviews.append(SavedGameReview(
            id: review.id, matchID: review.matchID, modelID: review.modelID,
            text: String(review.text.prefix(Self.maxReviewCharacters)),
            createdAt: review.createdAt
        ))
        reviews.sort { $0.createdAt > $1.createdAt }
        try store(Array(reviews.prefix(Self.maxSavedReviews)), key: Self.reviewsKey)
    }

    func deleteReview(matchID: MatchRecord.ID) async throws {
        var reviews = try allReviews()
        reviews.removeAll { $0.matchID == matchID }
        try store(reviews, key: Self.reviewsKey)
    }

    // MARK: - Storage

    private func allTargets() throws -> [GauntletTarget] {
        guard let data = defaults.data(forKey: Self.gauntletKey) else { return [] }
        return try JSONDecoder().decode([GauntletTarget].self, from: data).map(\.sanitized)
    }

    private func allReviews() throws -> [SavedGameReview] {
        guard let data = defaults.data(forKey: Self.reviewsKey) else { return [] }
        return try JSONDecoder().decode([SavedGameReview].self, from: data)
    }

    private func store<T: Encodable>(_ value: T, key: String) throws {
        defaults.set(try JSONEncoder().encode(value), forKey: key)
    }
}
