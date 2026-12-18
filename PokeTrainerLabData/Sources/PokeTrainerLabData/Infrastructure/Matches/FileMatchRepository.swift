import Foundation
import PokeTrainerLabDomain

/// One actor owns the local match and assessment archive. Each mutation
/// completes its read, update and atomic write without an actor suspension.
public actor FileMatchRepository: MatchRecordRepository, MatchupMatrixRepository, CompetitionBackupRepository,
    DeckVariantRepository, PersonalTournamentRepository {
    private struct Archive: Codable, VersionedJSONEnvelope {
        var version = 1
        var matches: [MatchRecord] = []
        var assessments: [MatchupEntry] = []
        /// Optional so archives written before variant tracking decode as-is;
        /// no schema migration is needed for this JSON store.
        var variants: [DeckVariant]?
        /// Optional so archives written before personal tournaments decode
        /// as-is; same versioned JSON archive, no migration.
        var personalTournaments: [PersonalTournament]?

        static var supportedVersion: Int { 1 }
        static var empty: Archive { Archive() }
    }

    private let archive: ResilientJSONArchive
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(fileURL: URL) {
        archive = ResilientJSONArchive(fileURL: fileURL)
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

    // MARK: - Deck variants

    public func variants(deckID: Deck.ID) throws -> [DeckVariant] {
        try load().variants?.filter { $0.deckID == deckID }
            .sorted { $0.createdAt < $1.createdAt } ?? []
    }

    public func allVariants() throws -> [DeckVariant] {
        try load().variants?.sorted { $0.createdAt < $1.createdAt } ?? []
    }

    public func save(_ variant: DeckVariant) throws {
        var archive = try load()
        var variants = archive.variants ?? []
        variants.removeAll { $0.id == variant.id }
        if variant.isCurrent {
            for index in variants.indices where variants[index].deckID == variant.deckID {
                variants[index].isCurrent = false
            }
        }
        variants.append(variant)
        archive.variants = variants
        try write(archive)
    }

    public func deleteVariant(id: DeckVariant.ID) throws {
        var archive = try load()
        archive.variants?.removeAll { $0.id == id }
        archive.matches = archive.matches.map { match in
            match.deckVariantID == id ? match.assigningVariant(nil) : match
        }
        try write(archive)
    }

    public func competitionBackup() throws -> CompetitionBackup {
        let archive = try load()
        return CompetitionBackup(
            matches: archive.matches,
            assessments: archive.assessments,
            variants: archive.variants ?? []
        )
    }

    public func mergeCompetitionBackup(_ backup: CompetitionBackup) throws {
        var archive = try load()
        // Variants merge by identity, then by content: the same list under a
        // different id reuses the stored variant and imported matches are
        // remapped to it, so statistics for one list stay summed.
        var variants = archive.variants ?? []
        var remappedVariantIDs: [DeckVariant.ID: DeckVariant.ID] = [:]
        for imported in backup.variants ?? [] {
            if let sameList = variants.first(where: {
                $0.deckID == imported.deckID && $0.contentHash == imported.contentHash
            }) {
                remappedVariantIDs[imported.id] = sameList.id
            } else {
                variants.removeAll { $0.id == imported.id }
                variants.append(imported)
            }
        }
        archive.variants = variants
        let importedMatches = backup.matches.map { match -> MatchRecord in
            guard let variantID = match.deckVariantID,
                  let remapped = remappedVariantIDs[variantID] else { return match }
            return match.assigningVariant(remapped)
        }
        let importedMatchIDs = Set(importedMatches.map(\.id))
        archive.matches.removeAll { importedMatchIDs.contains($0.id) }
        archive.matches.append(contentsOf: importedMatches)
        for entry in backup.assessments {
            archive.assessments.removeAll {
                $0.id == entry.id || ($0.deckID == entry.deckID && $0.opponentArchetype.normalized == entry.opponentArchetype.normalized)
            }
            archive.assessments.append(entry)
        }
        try write(archive)
    }

    // MARK: - Personal tournaments

    public func personalTournaments() throws -> [PersonalTournament] {
        try load().personalTournaments?
            .sorted { $0.date > $1.date } ?? []
    }

    public func save(_ tournament: PersonalTournament) throws {
        var archive = try load()
        var tournaments = archive.personalTournaments ?? []
        tournaments.removeAll { $0.id == tournament.id }
        tournaments.append(tournament)
        archive.personalTournaments = tournaments
        try write(archive)
    }

    public func deletePersonalTournament(id: UUID) throws {
        var archive = try load()
        archive.personalTournaments?.removeAll { $0.id == id }
        try write(archive)
    }

    /// Corruption recovery (backup `.bak`, quarantine, never a silent
    /// empty archive) lives in `ResilientJSONArchive`.
    private func load() throws -> Archive {
        try archive.load(Archive.self, decoder: decoder)
    }

    private func write(_ envelope: Archive) throws {
        try archive.save(envelope, encoder: encoder)
    }
}
