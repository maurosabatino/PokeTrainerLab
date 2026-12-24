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
    /// Last envelope read/written, stamp-validated against the file
    /// on every load (see `EnvelopeCache`).
    private var cache = EnvelopeCache<Archive>()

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
        try saveAll([match])
    }

    /// One load, one rewrite for the whole batch: iCloud apply used
    /// to reload and rewrite the entire archive (plus `.bak`) per
    /// match, O(n²) in archive size.
    public func saveAll(_ matches: [MatchRecord]) throws {
        guard !matches.isEmpty else { return }
        var archive = try load()
        let replaced = Set(matches.map(\.id))
        archive.matches = archive.matches.filter { !replaced.contains($0.id) }
            + Self.lastWins(matches, by: \.id)
        try write(archive)
    }

    public func delete(id: MatchRecord.ID) throws {
        try deleteAll(ids: [id])
    }

    public func deleteAll(ids: [MatchRecord.ID]) throws {
        guard !ids.isEmpty else { return }
        var archive = try load()
        let deleted = Set(ids)
        archive.matches.removeAll { deleted.contains($0.id) }
        try write(archive)
    }

    public func entries(deckID: Deck.ID) throws -> [MatchupEntry] {
        try load().assessments.filter { $0.deckID == deckID }.sorted {
            $0.opponentArchetype.normalized < $1.opponentArchetype.normalized
        }
    }

    public func save(_ entry: MatchupEntry) throws {
        try saveAll([entry])
    }

    public func saveAll(_ entries: [MatchupEntry]) throws {
        guard !entries.isEmpty else { return }
        var archive = try load()
        archive.assessments = Self.merging(entries, into: archive.assessments)
        try write(archive)
    }

    public func deleteEntry(id: MatchupEntry.ID) throws {
        try deleteEntries(ids: [id])
    }

    public func deleteEntries(ids: [MatchupEntry.ID]) throws {
        guard !ids.isEmpty else { return }
        var archive = try load()
        let deleted = Set(ids)
        archive.assessments.removeAll { deleted.contains($0.id) }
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
        try saveAll([variant])
    }

    /// Batch variant save in one rewrite, ending in exactly the
    /// state sequential saves would leave: last occurrence per ID
    /// survives (in last-occurrence order), and per deck the last
    /// `isCurrent` entry in batch order demotes every other variant
    /// of that deck — including when that entry is itself later
    /// superseded by a non-current version of the same ID, which
    /// leaves the deck with no current variant, as sequential
    /// saves would.
    public func saveAll(_ variants: [DeckVariant]) throws {
        guard !variants.isEmpty else { return }
        var archive = try load()
        archive.variants = Self.merging(variants, into: archive.variants ?? [])
        try write(archive)
    }

    public func deleteVariant(id: DeckVariant.ID) throws {
        try deleteVariants(ids: [id])
    }

    public func deleteVariants(ids: [DeckVariant.ID]) throws {
        guard !ids.isEmpty else { return }
        var archive = try load()
        let deleted = Set(ids)
        archive.variants?.removeAll { deleted.contains($0.id) }
        archive.matches = archive.matches.map { match in
            match.deckVariantID.map(deleted.contains) == true ? match.assigningVariant(nil) : match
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
        // Indexed by (deckID, contentHash) and by id so the merge is
        // O(n) instead of a scan-and-remove per imported variant.
        var variants = archive.variants ?? []
        var removedIndices: Set<Int> = []
        var indicesByContent: [String: [Int]] = [:]
        var contentHead: [String: Int] = [:]
        var indicesByID: [DeckVariant.ID: [Int]] = [:]
        for (index, variant) in variants.enumerated() {
            indicesByContent[Self.contentKey(of: variant), default: []].append(index)
            indicesByID[variant.id, default: []].append(index)
        }
        var remappedVariantIDs: [DeckVariant.ID: DeckVariant.ID] = [:]
        for imported in backup.variants ?? [] {
            let key = Self.contentKey(of: imported)
            let candidates = indicesByContent[key] ?? []
            var head = contentHead[key] ?? 0
            while head < candidates.count, removedIndices.contains(candidates[head]) {
                head += 1
            }
            contentHead[key] = head
            if head < candidates.count {
                remappedVariantIDs[imported.id] = variants[candidates[head]].id
            } else {
                for index in indicesByID[imported.id] ?? [] {
                    removedIndices.insert(index)
                }
                variants.append(imported)
                let index = variants.count - 1
                indicesByContent[key, default: []].append(index)
                indicesByID[imported.id, default: []].append(index)
            }
        }
        archive.variants = variants.enumerated()
            .filter { !removedIndices.contains($0.offset) }
            .map(\.element)
        let importedMatches = backup.matches.map { match -> MatchRecord in
            guard let variantID = match.deckVariantID,
                  let remapped = remappedVariantIDs[variantID] else { return match }
            return match.assigningVariant(remapped)
        }
        let importedMatchIDs = Set(importedMatches.map(\.id))
        archive.matches.removeAll { importedMatchIDs.contains($0.id) }
        archive.matches.append(contentsOf: importedMatches)
        archive.assessments = Self.merging(backup.assessments, into: archive.assessments)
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

    // MARK: - Batch merge helpers

    private static func contentKey(of variant: DeckVariant) -> String {
        "\(variant.deckID.uuidString)|\(variant.contentHash)"
    }

    /// Last occurrence per key wins, ordered by that occurrence.
    private static func lastWins<Element, Key: Hashable>(
        _ elements: [Element],
        by key: KeyPath<Element, Key>
    ) -> [Element] {
        var seen: Set<Key> = []
        var kept: [Element] = []
        for element in elements.reversed() where seen.insert(element[keyPath: key]).inserted {
            kept.append(element)
        }
        return kept.reversed()
    }

    /// Assessment merge with the sequential replacement rule (same
    /// ID or same `(deckID, opponentArchetype)` replaces), in O(n):
    /// a batch entry survives only if no later batch entry matches
    /// it by ID or key — later entries count even when they are
    /// themselves replaced, because sequentially their removal of
    /// the earlier entry already happened.
    private static func merging(_ batch: [MatchupEntry], into existing: [MatchupEntry]) -> [MatchupEntry] {
        guard !batch.isEmpty else { return existing }
        func key(of entry: MatchupEntry) -> String {
            "\(entry.deckID.uuidString)|\(entry.opponentArchetype.normalized)"
        }
        let batchIDs = Set(batch.map(\.id))
        let batchKeys = Set(batch.map(key(of:)))
        var seenIDs: Set<MatchupEntry.ID> = []
        var seenKeys: Set<String> = []
        var survivors: [MatchupEntry] = []
        for entry in batch.reversed() {
            if !seenIDs.contains(entry.id), !seenKeys.contains(key(of: entry)) {
                survivors.append(entry)
            }
            seenIDs.insert(entry.id)
            seenKeys.insert(key(of: entry))
        }
        let kept = existing.filter { !batchIDs.contains($0.id) && !batchKeys.contains(key(of: $0)) }
        return kept + survivors.reversed()
    }

    /// Variant merge described on `saveAll(_:)` for variants.
    private static func merging(_ batch: [DeckVariant], into existing: [DeckVariant]) -> [DeckVariant] {
        var lastOccurrenceIndex: [DeckVariant.ID: Int] = [:]
        var lastCurrentIndexByDeck: [Deck.ID: Int] = [:]
        for (index, variant) in batch.enumerated() {
            lastOccurrenceIndex[variant.id] = index
            if variant.isCurrent {
                lastCurrentIndexByDeck[variant.deckID] = index
            }
        }
        // The current winner per deck is the last current entry,
        // but only when it is also the surviving version of its ID.
        var currentWinnerIDByDeck: [Deck.ID: DeckVariant.ID] = [:]
        for (deckID, index) in lastCurrentIndexByDeck
        where lastOccurrenceIndex[batch[index].id] == index {
            currentWinnerIDByDeck[deckID] = batch[index].id
        }
        func demotedIfNeeded(_ variant: DeckVariant) -> DeckVariant {
            guard lastCurrentIndexByDeck[variant.deckID] != nil,
                  currentWinnerIDByDeck[variant.deckID] != variant.id,
                  variant.isCurrent else {
                return variant
            }
            var demoted = variant
            demoted.isCurrent = false
            return demoted
        }
        let replaced = Set(batch.map(\.id))
        let kept = existing.filter { !replaced.contains($0.id) }.map(demotedIfNeeded)
        let survivors = lastWins(batch, by: \.id).map(demotedIfNeeded)
        return kept + survivors
    }

    /// Corruption recovery (backup `.bak`, quarantine, never a silent
    /// empty archive) lives in `ResilientJSONArchive`.
    private func load() throws -> Archive {
        if let cached = cache.envelope(fileURL: archive.fileURL, fileManager: .default) {
            return cached
        }
        do {
            let envelope = try archive.load(Archive.self, decoder: decoder)
            cache.store(envelope, fileURL: archive.fileURL, fileManager: .default)
            return envelope
        } catch {
            cache.invalidate()
            throw error
        }
    }

    private func write(_ envelope: Archive) throws {
        do {
            try archive.save(envelope, encoder: encoder)
        } catch {
            // The primary may already hold the new envelope (backup
            // write failed): never serve the pre-save cache again.
            cache.invalidate()
            throw error
        }
        cache.store(envelope, fileURL: archive.fileURL, fileManager: .default)
        NotificationCenter.default.post(name: .userDataLocalArchiveChanged, object: nil)
    }
}
