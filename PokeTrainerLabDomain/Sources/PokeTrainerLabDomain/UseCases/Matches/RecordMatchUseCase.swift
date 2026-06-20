import Foundation

/// Persists a match record. Single responsibility — validation, archetype
/// normalisation and statistics are downstream concerns.
public struct RecordMatchUseCase: Sendable {
    public init() {}

    public func execute(_ match: MatchRecord, repository: MatchRecordRepository) async throws {
        try await repository.save(match)
    }
}

/// Removes a previously-recorded match. Surfaces `notFound` if the id is unknown
/// so callers can disambiguate a stale UI from an actual delete failure.
public struct DeleteMatchUseCase: Sendable {
    public init() {}

    public func execute(matchID: MatchRecord.ID, repository: MatchRecordRepository) async throws {
        guard try await repository.match(id: matchID) != nil else {
            throw MatchRecordRepositoryError.notFound(id: matchID)
        }
        try await repository.delete(id: matchID)
    }
}
