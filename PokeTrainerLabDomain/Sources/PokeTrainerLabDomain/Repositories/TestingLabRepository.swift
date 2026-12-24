import Foundation

/// Curated gauntlet targets, stored locally. Small user data; the app
/// implementation keeps it in UserDefaults JSON like the price watchlist,
/// so no database migration is involved.
public protocol GauntletRepository: Sendable {
    func targets(deckID: Deck.ID) async throws -> [GauntletTarget]
    func save(_ target: GauntletTarget) async throws
    func deleteTarget(id: GauntletTarget.ID) async throws
}

/// A saved AI game review. Saving is opt-in per review: nothing is
/// persisted unless the player explicitly keeps the model's answer.
public struct SavedGameReview: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let matchID: MatchRecord.ID
    public let modelID: String
    public let text: String
    public let createdAt: Date

    public init(
        id: UUID = UUID(), matchID: MatchRecord.ID, modelID: String,
        text: String, createdAt: Date = Date()
    ) {
        self.id = id
        self.matchID = matchID
        self.modelID = modelID
        self.text = text
        self.createdAt = createdAt
    }
}

public protocol GameReviewRepository: Sendable {
    func review(matchID: MatchRecord.ID) async throws -> SavedGameReview?
    func save(_ review: SavedGameReview) async throws
    func deleteReview(matchID: MatchRecord.ID) async throws
}
