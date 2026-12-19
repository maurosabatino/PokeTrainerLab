import Foundation

public protocol MatchRecordRepository: Sendable {
    func matches() async throws -> [MatchRecord]
    func match(id: MatchRecord.ID) async throws -> MatchRecord?
    func matches(deckID: Deck.ID) async throws -> [MatchRecord]
    func matches(in dateRange: ClosedRange<Date>) async throws -> [MatchRecord]
    func save(_ match: MatchRecord) async throws
    /// Batch save for iCloud apply: one archive load/rewrite for the
    /// whole batch (O(n)), not one per match (O(n²)). Later entries
    /// win on duplicate IDs, as sequential `save` calls would leave
    /// them; a failure applies nothing.
    func saveAll(_ matches: [MatchRecord]) async throws
    func delete(id: MatchRecord.ID) async throws
    /// Batch delete, same one-rewrite contract; unknown IDs ignored.
    func deleteAll(ids: [MatchRecord.ID]) async throws
}

public extension MatchRecordRepository {
    func saveAll(_ matches: [MatchRecord]) async throws {
        for match in matches {
            try await save(match)
        }
    }

    func deleteAll(ids: [MatchRecord.ID]) async throws {
        for id in ids {
            try await delete(id: id)
        }
    }
}

public protocol MatchupMatrixRepository: Sendable {
    func entries(deckID: Deck.ID) async throws -> [MatchupEntry]
    func save(_ entry: MatchupEntry) async throws
    /// Batch save, one archive rewrite. The per-entry replacement
    /// rule is unchanged: an entry replaces any stored entry with
    /// the same ID or the same `(deckID, opponentArchetype)`, and
    /// later batch entries win over earlier ones.
    func saveAll(_ entries: [MatchupEntry]) async throws
    func deleteEntry(id: MatchupEntry.ID) async throws
    /// Batch delete, same one-rewrite contract; unknown IDs ignored.
    func deleteEntries(ids: [MatchupEntry.ID]) async throws
}

public extension MatchupMatrixRepository {
    func saveAll(_ entries: [MatchupEntry]) async throws {
        for entry in entries {
            try await save(entry)
        }
    }

    func deleteEntries(ids: [MatchupEntry.ID]) async throws {
        for id in ids {
            try await deleteEntry(id: id)
        }
    }
}

public struct CompetitionBackup: Codable, Sendable, Equatable {
    public let matches: [MatchRecord]
    public let assessments: [MatchupEntry]
    /// Variant snapshots the matches refer to. Optional so backups written
    /// before variant tracking still decode.
    public let variants: [DeckVariant]?

    public init(matches: [MatchRecord], assessments: [MatchupEntry], variants: [DeckVariant]? = nil) {
        self.matches = matches
        self.assessments = assessments
        self.variants = variants
    }
}

public protocol CompetitionBackupRepository: Sendable {
    func competitionBackup() async throws -> CompetitionBackup
    func mergeCompetitionBackup(_ backup: CompetitionBackup) async throws
}
