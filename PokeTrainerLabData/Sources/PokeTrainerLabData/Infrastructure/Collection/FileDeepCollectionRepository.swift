import Foundation
import PokeTrainerLabDomain

/// v1.1 deep-collection archive (`deep-collection.json` beside the
/// deck/competition archives). A versioned JSON envelope over
/// `ResilientJSONArchive` — deliberately not a GRDB migration: the
/// catalog/ownership schema is untouched, a library without this
/// file simply reads as "no locations, everything unassigned, empty
/// ledger", and corruption recovery/quarantine match the other
/// user-data archives. Backup export includes this payload; iCloud
/// sync does not move it yet (ownership still syncs) — declared in
/// the deep-collection UI, never implied.
public actor FileDeepCollectionRepository: DeepCollectionRepository {
    private struct Envelope: VersionedJSONEnvelope {
        var version: Int
        var backup: DeepCollectionBackup

        static var supportedVersion: Int { 1 }
        static var empty: Envelope {
            Envelope(version: supportedVersion, backup: DeepCollectionBackup())
        }

        private enum CodingKeys: String, CodingKey {
            case version, backup
        }

        init(version: Int, backup: DeepCollectionBackup) {
            self.version = version
            self.backup = backup
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            version = try container.decode(Int.self, forKey: .version)
            // Absent payload (early/partial archive) reads as empty
            // rather than quarantining the user's file.
            backup = try container.decodeIfPresent(
                DeepCollectionBackup.self, forKey: .backup
            ) ?? DeepCollectionBackup()
        }
    }

    private let archive: ResilientJSONArchive
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var cache = EnvelopeCache<Envelope>()

    public init(fileURL: URL, fileManager: FileManager = .default) {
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
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true
        )
        self.init(
            fileURL: applicationSupportURL
                .appendingPathComponent("Collection", isDirectory: true)
                .appendingPathComponent("deep-collection.json"),
            fileManager: fileManager
        )
    }

    public func locations() throws -> [StorageLocation] {
        try load().locations.sorted {
            ($0.sortOrder, $0.name.lowercased()) < ($1.sortOrder, $1.name.lowercased())
        }
    }

    public func saveLocation(_ location: StorageLocation) throws {
        var state = try load()
        state.locations.removeAll { $0.id == location.id }
        state.locations.append(location)
        try save(state)
    }

    public func placements() throws -> [CopyPlacement] {
        try load().placements
    }

    public func savePlacements(
        _ placements: [CopyPlacement], for variantID: String
    ) throws {
        try replacePlacements([variantID: placements])
    }

    private func replacePlacements(_ byVariantID: [String: [CopyPlacement]]) throws {
        guard !byVariantID.isEmpty else { return }
        var state = try load()
        state.placements.removeAll { byVariantID[$0.variantID] != nil }
        for variantID in byVariantID.keys.sorted() {
            state.placements.append(contentsOf: (byVariantID[variantID] ?? []).filter {
                $0.variantID == variantID && $0.quantity > 0
            })
        }
        try save(state)
    }

    public func savePlacementsBatch(
        _ placementsByVariantID: [String: [CopyPlacement]]
    ) throws {
        try replacePlacements(placementsByVariantID)
    }

    public func ledgerEntries() throws -> [LedgerEntry] {
        try load().ledger.sorted {
            ($0.occurredAt, $0.createdAt) < ($1.occurredAt, $1.createdAt)
        }
    }

    /// Append-only: identical replays are no-ops, a changed entry
    /// with an existing id throws and nothing is written.
    public func appendLedger(_ entries: [LedgerEntry]) throws {
        guard !entries.isEmpty else { return }
        var state = try load()
        let oldCount = state.ledger.count
        var entriesByID = Dictionary(state.ledger.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for entry in entries {
            if let existing = entriesByID[entry.id] {
                guard existing == entry else {
                    throw DeepCollectionError.appendOnlyConflict(entryID: entry.id)
                }
            } else {
                entriesByID[entry.id] = entry
                state.ledger.append(entry)
            }
        }
        if state.ledger.count != oldCount { try save(state) }
    }

    public func priceSnapshots() throws -> [PriceSnapshot] {
        try load().priceSnapshots.sorted { $0.capturedAt < $1.capturedAt }
    }

    public func appendPriceSnapshots(_ snapshots: [PriceSnapshot]) throws {
        var state = try load()
        let known = Set(state.priceSnapshots.map(\.id))
        let fresh = snapshots.filter { !known.contains($0.id) && $0.amount.isFinite }
        guard !fresh.isEmpty else { return }
        state.priceSnapshots.append(contentsOf: fresh)
        try save(state)
    }

    public func sweepSessions() throws -> [SweepScanSession] {
        try load().sweepSessions.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func saveSweepSession(_ session: SweepScanSession) throws {
        var state = try load()
        state.sweepSessions.removeAll { $0.id == session.id }
        state.sweepSessions.append(session)
        try save(state)
    }

    public func deleteSweepSession(id: UUID) throws {
        var state = try load()
        state.sweepSessions.removeAll { $0.id == id }
        try save(state)
    }

    public func deepCollectionBackup() throws -> DeepCollectionBackup {
        try load()
    }

    public func mergeDeepCollectionBackup(_ backup: DeepCollectionBackup) throws {
        let merged = try DeepCollectionMerge.merged(local: load(), incoming: backup)
        try save(merged)
    }

    // MARK: Archive plumbing

    private func load() throws -> DeepCollectionBackup {
        if let cached = cache.envelope(fileURL: archive.fileURL, fileManager: fileManager) {
            return cached.backup
        }
        let envelope = try archive.load(Envelope.self, decoder: decoder)
        cache.store(envelope, fileURL: archive.fileURL, fileManager: fileManager)
        return envelope.backup
    }

    private func save(_ state: DeepCollectionBackup) throws {
        let envelope = Envelope(version: Envelope.supportedVersion, backup: state)
        do {
            try archive.save(envelope, encoder: encoder)
        } catch {
            // Primary may already hold the new envelope (backup write
            // failed): drop the cache so the next load re-reads disk.
            cache.invalidate()
            throw error
        }
        cache.store(envelope, fileURL: archive.fileURL, fileManager: fileManager)
    }
}
