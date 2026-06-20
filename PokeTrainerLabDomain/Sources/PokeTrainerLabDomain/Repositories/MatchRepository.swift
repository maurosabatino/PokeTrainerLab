import Foundation

public protocol MatchRecordRepository: Sendable {
    func matches() async throws -> [MatchRecord]
    func match(id: MatchRecord.ID) async throws -> MatchRecord?
    func matches(deckID: Deck.ID) async throws -> [MatchRecord]
    func matches(in dateRange: ClosedRange<Date>) async throws -> [MatchRecord]
    func save(_ match: MatchRecord) async throws
    func delete(id: MatchRecord.ID) async throws
}

public protocol MatchupMatrixRepository: Sendable {
    func entries(deckID: Deck.ID) async throws -> [MatchupEntry]
    func save(_ entry: MatchupEntry) async throws
    func delete(id: MatchupEntry.ID) async throws
}
