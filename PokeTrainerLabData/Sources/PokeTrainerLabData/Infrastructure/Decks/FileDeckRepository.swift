import Foundation
import PokeTrainerLabDomain

public actor FileDeckRepository: DeckRepository, DeckNoteRepository {
    private let archive: ResilientJSONArchive
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    /// Last envelope read/written, stamp-validated against the file
    /// on every load (see `EnvelopeCache`): repeated reads no longer
    /// decode the whole archive, external rewrites still win.
    private var cache = EnvelopeCache<DeckStorageEnvelope>()

    public init(
        fileURL: URL,
        fileManager: FileManager = .default
    ) {
        archive = ResilientJSONArchive(fileURL: fileURL, fileManager: fileManager)
        self.fileManager = fileManager

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    public init(fileManager: FileManager = .default) throws {
        let applicationSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        self.init(
            fileURL: applicationSupportURL
                .appendingPathComponent("Decks", isDirectory: true)
                .appendingPathComponent("decks.json"),
            fileManager: fileManager
        )
    }

    public func decks() async throws -> [Deck] {
        try loadEnvelope().decks
    }

    public func deck(id: Deck.ID) async throws -> Deck? {
        try loadEnvelope().decks.first { $0.id == id }
    }

    public func save(_ deck: Deck) async throws {
        try await saveAll([deck])
    }

    public func replace(_ deck: Deck, expected: Deck?) async throws {
        let envelope = try loadEnvelope()
        guard envelope.decks.first(where: { $0.id == deck.id }) == expected else {
            throw DeckRepositoryConflict.changedSinceRead
        }
        try saveEnvelope(DeckStorageEnvelope(
            decks: Self.merging([deck], into: envelope.decks).sorted { $0.name < $1.name },
            notes: envelope.notes
        ))
    }

    /// One load, one rewrite for the whole batch. Restore/iCloud
    /// apply used to reload and rewrite the entire archive (plus
    /// `.bak`) per deck: O(n²) in archive size.
    public func saveAll(_ decks: [Deck]) async throws {
        guard !decks.isEmpty else { return }
        let envelope = try loadEnvelope()
        try saveEnvelope(DeckStorageEnvelope(
            decks: Self.merging(decks, into: envelope.decks).sorted { $0.name < $1.name },
            notes: envelope.notes
        ))
    }

    /// Actor-isolated compare-and-apply, using the payload the sync pass read.
    /// A user edit made meanwhile never gets overwritten by a stale pull.
    func applyCloudDecks(upserts: [Deck], deletes: [Deck.ID], expected: [String: SyncRecordEnvelope]) throws {
        guard !upserts.isEmpty || !deletes.isEmpty else { return }
        let envelope = try loadEnvelope()
        let existing = Dictionary(envelope.decks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for id in Set(upserts.map(\.id) + deletes) {
            let prior = expected["deck:\(id.uuidString)"]
            let actual = try existing[id].map { try SyncEnvelopeMapper.envelope(deck: $0, updatedAt: .distantPast).payload }
            guard actual == (prior?.isTombstone == false ? prior?.payload : nil) else { throw CloudKitSyncConflict.localChanged }
        }
        let deleted = Set(deletes)
        try saveEnvelope(DeckStorageEnvelope(
            decks: Self.merging(upserts, into: envelope.decks.filter { !deleted.contains($0.id) }).sorted { $0.name < $1.name },
            notes: envelope.notes?.filter { !deleted.contains($0.deckID) }
        ))
    }

    /// One actor-isolated load and write. Unlike saveAll, never overwrites
    /// an existing local deck; a repeat bootstrap is a no-op.
    public func insertMissingCloudDecks(_ decks: [Deck]) async throws -> Int {
        let envelope = try loadEnvelope()
        var ids = Set(envelope.decks.map(\.id))
        let missing = decks.filter { ids.insert($0.id).inserted }
        guard !missing.isEmpty else { return 0 }
        try saveEnvelope(DeckStorageEnvelope(
            decks: (envelope.decks + missing).sorted { $0.name < $1.name },
            notes: envelope.notes
        ))
        return missing.count
    }

    public func delete(id: Deck.ID) async throws {
        try await deleteAll(ids: [id])
    }

    public func deleteAll(ids: [Deck.ID]) async throws {
        guard !ids.isEmpty else { return }
        let envelope = try loadEnvelope()
        let deleted = Set(ids)
        try saveEnvelope(DeckStorageEnvelope(
            decks: envelope.decks.filter { !deleted.contains($0.id) },
            notes: envelope.notes?.filter { !deleted.contains($0.deckID) }
        ))
    }

    public func notes(for deckIDs: [Deck.ID]) async throws -> [DeckNote] {
        guard !deckIDs.isEmpty else { return [] }
        let notes = try loadEnvelope().notes ?? []
        let byID = Dictionary(notes.map { ($0.deckID, $0) }, uniquingKeysWith: { first, _ in first })
        return deckIDs.compactMap { byID[$0] }
    }

    public func note(for deckID: Deck.ID) async throws -> DeckNote? {
        try loadEnvelope().notes?.first { $0.deckID == deckID }
    }

    public func save(_ note: DeckNote) async throws {
        try await saveAll([note])
    }

    /// Validates every note's deck before writing, so a bad note
    /// cannot leave a half-restored batch behind.
    public func saveAll(_ notes: [DeckNote]) async throws {
        guard !notes.isEmpty else { return }
        let envelope = try loadEnvelope()
        let deckIDs = Set(envelope.decks.map(\.id))
        for note in notes where !deckIDs.contains(note.deckID) {
            throw FileDeckRepositoryError.deckNotFound(note.deckID)
        }
        let replaced = Set(notes.map(\.deckID))
        let kept = (envelope.notes ?? []).filter { !replaced.contains($0.deckID) }
        try saveEnvelope(DeckStorageEnvelope(
            decks: envelope.decks,
            notes: kept + Self.lastWins(notes, by: \.deckID)
        ))
    }

    public func delete(for deckID: Deck.ID) async throws {
        try await deleteAll(for: [deckID])
    }

    public func deleteAll(for deckIDs: [Deck.ID]) async throws {
        guard !deckIDs.isEmpty else { return }
        let envelope = try loadEnvelope()
        let deleted = Set(deckIDs)
        guard let notes = envelope.notes, notes.contains(where: { deleted.contains($0.deckID) }) else {
            return
        }
        try saveEnvelope(DeckStorageEnvelope(
            decks: envelope.decks,
            notes: notes.filter { !deleted.contains($0.deckID) }
        ))
    }

    /// Untouched decks keep their stored order; batch decks follow
    /// in last-occurrence order (a re-saved deck moves to the end,
    /// exactly as sequential saves leave it before the name sort).
    private static func merging(_ batch: [Deck], into existing: [Deck]) -> [Deck] {
        let replaced = Set(batch.map(\.id))
        return existing.filter { !replaced.contains($0.id) } + lastWins(batch, by: \.id)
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

    /// Corruption recovery (backup `.bak`, quarantine, never a silent
    /// empty archive) lives in `ResilientJSONArchive`; this repository
    /// only maps the version error onto its public error type.
    private func loadEnvelope() throws -> DeckStorageEnvelope {
        if let cached = cache.envelope(fileURL: archive.fileURL, fileManager: fileManager) {
            return cached
        }
        do {
            let envelope = try archive.load(DeckStorageEnvelope.self, decoder: decoder)
            cache.store(envelope, fileURL: archive.fileURL, fileManager: fileManager)
            return envelope
        } catch JSONArchiveError.unsupportedVersion(let version) {
            cache.invalidate()
            throw FileDeckRepositoryError.unsupportedVersion(version)
        } catch {
            cache.invalidate()
            throw error
        }
    }

    private func saveEnvelope(_ envelope: DeckStorageEnvelope) throws {
        do {
            try archive.save(envelope, encoder: encoder)
        } catch {
            // The primary may already hold the new envelope (backup
            // write failed): never serve the pre-save cache again.
            cache.invalidate()
            throw error
        }
        cache.store(envelope, fileURL: archive.fileURL, fileManager: fileManager)
        NotificationCenter.default.post(name: .userDataLocalArchiveChanged, object: nil)
    }
}
