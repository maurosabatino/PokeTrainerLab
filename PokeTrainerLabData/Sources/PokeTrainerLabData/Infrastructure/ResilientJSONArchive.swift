import Foundation

/// A versioned JSON envelope stored as a single file (decks, competition).
/// `empty` is the value for "no archive yet"; it is only ever returned
/// when neither the primary file nor its backup exists.
protocol VersionedJSONEnvelope: Codable {
    var version: Int { get }
    static var supportedVersion: Int { get }
    static var empty: Self { get }
}

public enum JSONArchiveError: Error, Equatable {
    /// The file decoded but declares a version this build does not know.
    /// The file is left exactly as found: it may belong to a newer build,
    /// and quarantining or overwriting it would destroy that data.
    case unsupportedVersion(Int)
    /// Primary (and backup, when present) could not be decoded. The
    /// corrupt bytes were moved aside to these quarantine URLs, never
    /// deleted. This error is thrown once: the next load sees no primary
    /// and no backup and returns `empty`, so the archive is loud about
    /// the loss instead of silently empty, but never permanently bricked.
    case unrecoverableArchive(quarantined: [URL])
}

/// In-memory copy of the last envelope an actor loaded or wrote,
/// validated against the primary file's stamp (modification date +
/// size) on every read. A hit skips reading and decoding the whole
/// archive (performance audit 2026-12-19: decode on every read, even
/// twice in parallel); a stamp mismatch — another repository
/// instance or an external edit rewrote the file — falls back to a
/// full `ResilientJSONArchive.load`, recovery included. Only a
/// present primary file can hit: an absent primary always goes
/// through recovery, so a `.bak` appearing beside it is honoured.
/// Residual risk, accepted: an external rewrite preserving both
/// size and modification date to the filesystem's resolution would
/// serve the cached envelope until the next write through this
/// actor; archives are app-private, so no such writer is expected.
struct EnvelopeCache<Envelope> {
    private struct Stamp: Equatable {
        let modificationDate: Date
        let fileSize: Int
    }

    private var cached: (stamp: Stamp, envelope: Envelope)?

    mutating func envelope(fileURL: URL, fileManager: FileManager) -> Envelope? {
        guard let cached, let stamp = Self.stamp(of: fileURL, fileManager: fileManager),
              stamp == cached.stamp else {
            return nil
        }
        return cached.envelope
    }

    /// Records `envelope` as the file's current content. Call after
    /// a successful load or save; when the primary is absent (empty
    /// archive) nothing is cached, so recovery runs again next read.
    mutating func store(_ envelope: Envelope, fileURL: URL, fileManager: FileManager) {
        if let stamp = Self.stamp(of: fileURL, fileManager: fileManager) {
            cached = (stamp, envelope)
        } else {
            cached = nil
        }
    }

    mutating func invalidate() {
        cached = nil
    }

    private static func stamp(of fileURL: URL, fileManager: FileManager) -> Stamp? {
        guard let attributes = try? fileManager.attributesOfItem(atPath: fileURL.path),
              let modificationDate = attributes[.modificationDate] as? Date,
              let fileSize = attributes[.size] as? Int else {
            return nil
        }
        return Stamp(modificationDate: modificationDate, fileSize: fileSize)
    }
}

/// File storage for one `VersionedJSONEnvelope` with corruption recovery.
///
/// Layout beside the primary file (`decks.json`):
/// - `decks.json.bak` — copy of the last successfully written envelope,
///   refreshed on every save.
/// - `decks.json.corrupt-<timestamp>` — quarantined undecodable bytes,
///   kept for manual recovery; never deleted by this type.
///
/// Load order: primary, then backup (restoring it as the new primary),
/// then `empty` only when neither exists. A decode failure quarantines
/// the corrupt file before falling back, so recovery never overwrites
/// the evidence. Typed envelope + encoder/decoder are passed in; no
/// closure-parameterised decode/validate hooks.
struct ResilientJSONArchive {
    let fileURL: URL
    private let fileManager: FileManager

    init(fileURL: URL, fileManager: FileManager = .default) {
        self.fileURL = fileURL
        self.fileManager = fileManager
    }

    var backupURL: URL {
        fileURL.appendingPathExtension("bak")
    }

    func load<Envelope: VersionedJSONEnvelope>(
        _ type: Envelope.Type,
        decoder: JSONDecoder
    ) throws -> Envelope {
        if let primary = try readIfPresent(fileURL) {
            do {
                return try decode(primary, as: type, decoder: decoder)
            } catch let error as JSONArchiveError {
                throw error
            } catch {
                let quarantined = try quarantine(fileURL)
                return try recoverFromBackup(type, decoder: decoder, quarantined: [quarantined])
            }
        }
        if fileManager.fileExists(atPath: backupURL.path) {
            return try recoverFromBackup(type, decoder: decoder, quarantined: [])
        }
        return Envelope.empty
    }

    func save<Envelope: VersionedJSONEnvelope>(
        _ envelope: Envelope,
        encoder: JSONEncoder
    ) throws {
        try fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try encoder.encode(envelope)
        try data.write(to: fileURL, options: .atomic)
        // Backup second: if this write fails the error propagates, so a
        // stale backup is never silent, while the primary already holds
        // the new envelope and a retry of the same save is idempotent.
        try data.write(to: backupURL, options: .atomic)
    }

    // MARK: - Recovery

    private func recoverFromBackup<Envelope: VersionedJSONEnvelope>(
        _ type: Envelope.Type,
        decoder: JSONDecoder,
        quarantined: [URL]
    ) throws -> Envelope {
        guard let backup = try readIfPresent(backupURL) else {
            throw JSONArchiveError.unrecoverableArchive(quarantined: quarantined)
        }
        do {
            let envelope = try decode(backup, as: type, decoder: decoder)
            // Restore the backup as the primary so the next load is a
            // normal one and the recovered state is what later saves
            // build on.
            try backup.write(to: fileURL, options: .atomic)
            return envelope
        } catch let error as JSONArchiveError {
            throw error
        } catch {
            let quarantinedBackup = try quarantine(backupURL)
            throw JSONArchiveError.unrecoverableArchive(
                quarantined: quarantined + [quarantinedBackup]
            )
        }
    }

    private func decode<Envelope: VersionedJSONEnvelope>(
        _ data: Data,
        as type: Envelope.Type,
        decoder: JSONDecoder
    ) throws -> Envelope {
        let envelope = try decoder.decode(type, from: data)
        guard envelope.version == Envelope.supportedVersion else {
            throw JSONArchiveError.unsupportedVersion(envelope.version)
        }
        return envelope
    }

    /// `nil` only when the file does not exist; other IO errors throw so
    /// a permission problem is never mistaken for an empty archive.
    private func readIfPresent(_ url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    /// Moves a corrupt file aside with a timestamped name. The suffix
    /// keeps successive corruptions from overwriting each other.
    private func quarantine(_ url: URL) throws -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        var destination = url.appendingPathExtension("corrupt-\(formatter.string(from: Date()))")
        var attempt = 2
        while fileManager.fileExists(atPath: destination.path) {
            destination = url.appendingPathExtension(
                "corrupt-\(formatter.string(from: Date()))-\(attempt)"
            )
            attempt += 1
        }
        try fileManager.moveItem(at: url, to: destination)
        return destination
    }
}
