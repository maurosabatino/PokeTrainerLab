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
    func deleteEntry(id: MatchupEntry.ID) async throws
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
