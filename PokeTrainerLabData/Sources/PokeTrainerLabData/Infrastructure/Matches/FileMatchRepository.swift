import Foundation
import PokeTrainerLabDomain

/// One actor owns the local match and assessment archive. Each mutation
/// completes its read, update and atomic write without an actor suspension.
public actor FileMatchRepository: MatchRecordRepository, MatchupMatrixRepository, CompetitionBackupRepository {
    private struct Archive: Codable {
        var version = 1
        var matches: [MatchRecord] = []
        var assessments: [MatchupEntry] = []
    }

    private enum ArchiveError: Error {
        case unsupportedVersion(Int)
    }

    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public init(fileManager: FileManager = .default) throws {
        let directory = try fileManager.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        self.init(fileURL: directory.appendingPathComponent("Decks", isDirectory: true).appendingPathComponent("competition.json"))
    }

    public func matches() throws -> [MatchRecord] {
        try load().matches.sorted {
            if $0.playedAt != $1.playedAt { return $0.playedAt > $1.playedAt }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    public func match(id: MatchRecord.ID) throws -> MatchRecord? {
        try load().matches.first { $0.id == id }
    }

    public func matches(deckID: Deck.ID) throws -> [MatchRecord] {
        try matches().filter { $0.deckID == deckID }
    }

    public func matches(in dateRange: ClosedRange<Date>) throws -> [MatchRecord] {
        try matches().filter { dateRange.contains($0.playedAt) }
    }

    public func save(_ match: MatchRecord) throws {
        var archive = try load()
        archive.matches.removeAll { $0.id == match.id }
        archive.matches.append(match)
        try write(archive)
    }

    public func delete(id: MatchRecord.ID) throws {
        var archive = try load()
        archive.matches.removeAll { $0.id == id }
        try write(archive)
    }

    public func entries(deckID: Deck.ID) throws -> [MatchupEntry] {
        try load().assessments.filter { $0.deckID == deckID }.sorted {
            $0.opponentArchetype.normalized < $1.opponentArchetype.normalized
        }
    }

    public func save(_ entry: MatchupEntry) throws {
        var archive = try load()
        archive.assessments.removeAll {
            $0.id == entry.id || ($0.deckID == entry.deckID && $0.opponentArchetype.normalized == entry.opponentArchetype.normalized)
        }
        archive.assessments.append(entry)
        try write(archive)
    }

    public func deleteEntry(id: MatchupEntry.ID) throws {
        var archive = try load()
        archive.assessments.removeAll { $0.id == id }
        try write(archive)
    }

    public func competitionBackup() throws -> CompetitionBackup {
        let archive = try load()
        return CompetitionBackup(matches: archive.matches, assessments: archive.assessments)
    }

    public func mergeCompetitionBackup(_ backup: CompetitionBackup) throws {
        var archive = try load()
        let importedMatchIDs = Set(backup.matches.map(\.id))
        archive.matches.removeAll { importedMatchIDs.contains($0.id) }
        archive.matches.append(contentsOf: backup.matches)
        for entry in backup.assessments {
            archive.assessments.removeAll {
                $0.id == entry.id || ($0.deckID == entry.deckID && $0.opponentArchetype.normalized == entry.opponentArchetype.normalized)
            }
            archive.assessments.append(entry)
        }
        try write(archive)
    }

    private func load() throws -> Archive {
        do {
            let archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: fileURL))
            guard archive.version == 1 else { throw ArchiveError.unsupportedVersion(archive.version) }
            return archive
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return Archive()
        }
    }

    private func write(_ archive: Archive) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(archive).write(to: fileURL, options: .atomic)
    }
}
