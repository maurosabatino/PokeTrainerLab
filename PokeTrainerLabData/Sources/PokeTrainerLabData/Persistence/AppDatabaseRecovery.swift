import Foundation
import GRDB

/// How `AppDatabase.onDisk(at:)` recovered from a corrupt database
/// file. The quarantined bytes are kept for manual recovery and are
/// never deleted by the app.
public enum AppDatabaseRecovery: Sendable, Equatable {
    /// Only the `-wal`/`-shm` sidecars were corrupt and were moved
    /// aside; the main file opened afterwards. Writes that lived
    /// only in the WAL may be missing, so local absence is not
    /// evidence of user deletion for this launch.
    case walQuarantined(files: [URL])
    /// The main database file itself was unreadable and was moved
    /// aside; the opened database is fresh and empty.
    case databaseQuarantined(files: [URL])

    public var quarantinedFiles: [URL] {
        switch self {
        case .walQuarantined(let files), .databaseQuarantined(let files):
            return files
        }
    }
}

extension AppDatabaseRecovery {
    /// Opens the disk database, quarantining provably corrupt files
    /// and retrying instead of crashing the app at launch.
    ///
    /// The ladder is deliberately conservative:
    /// 1. Strict open (pre-migration backup + pool + migrator).
    /// 2. On failure, probe readability with `PRAGMA quick_check`.
    ///    A readable database is never quarantined — migration,
    ///    backup, permission, or disk-full failures rethrow with the
    ///    file exactly as found.
    /// 3. A corrupt database first loses only its sidecars
    ///    (`-wal`/`-shm`/`-journal`) to quarantine and retries; the
    ///    main file often still holds every checkpointed row.
    /// 4. Still corrupt: main file and sidecars are quarantined and
    ///    a fresh database is created. The recovery is reported on
    ///    the returned `AppDatabase` so sync can treat ownership as
    ///    unavailable instead of tombstoning the cloud copy.
    static func openOnDisk(
        at url: URL,
        fileManager: FileManager = .default,
        now: Date = Date()
    ) throws -> AppDatabase {
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        do {
            return try AppDatabase.openOnDiskStrict(at: url)
        } catch let originalError {
            guard isCorrupt(databaseURL: url, fileManager: fileManager) else {
                throw originalError
            }
            var quarantined: [URL] = []
            let sidecars = sidecarURLs(for: url).filter {
                fileManager.fileExists(atPath: $0.path)
            }
            if !sidecars.isEmpty {
                quarantined += try quarantine(
                    files: sidecars, beside: url, fileManager: fileManager, now: now
                )
                do {
                    return try AppDatabase.openOnDiskStrict(
                        at: url, recovery: .walQuarantined(files: quarantined)
                    )
                } catch {
                    // Fall through only if the main file is still
                    // provably corrupt; a now-readable database that
                    // fails migration/backup stays exactly as found.
                    guard isCorrupt(databaseURL: url, fileManager: fileManager) else {
                        throw originalError
                    }
                }
            }
            let remaining = ([url] + sidecarURLs(for: url)).filter {
                fileManager.fileExists(atPath: $0.path)
            }
            quarantined += try quarantine(
                files: remaining, beside: url, fileManager: fileManager, now: now
            )
            return try AppDatabase.openOnDiskStrict(
                at: url, recovery: .databaseQuarantined(files: quarantined)
            )
        }
    }

    /// True only when the file exists, is non-empty, and SQLite
    /// cannot read it as a healthy database. A missing/empty file is
    /// a fresh install, not corruption.
    static func isCorrupt(databaseURL: URL, fileManager: FileManager = .default) -> Bool {
        guard let attributes = try? fileManager.attributesOfItem(atPath: databaseURL.path),
              (attributes[.size] as? NSNumber)?.intValue ?? 0 > 0 else {
            return false
        }
        do {
            let queue = try DatabaseQueue(path: databaseURL.path)
            let rows = try queue.read { db in
                try String.fetchAll(db, sql: "PRAGMA quick_check")
            }
            return rows != ["ok"]
        } catch {
            return true
        }
    }

    private static func sidecarURLs(for url: URL) -> [URL] {
        ["-wal", "-shm", "-journal"].map {
            URL(fileURLWithPath: url.path + $0)
        }
    }

    /// Moves files into `Quarantine/` beside the database, keeping
    /// the sidecar suffix association (`<base>.sqlite-wal` beside
    /// `<base>.sqlite`) so the set can be inspected or restored
    /// together. Moves, never copies or deletes: the original path
    /// is freed for the fresh database and the bytes survive.
    private static func quarantine(
        files: [URL],
        beside databaseURL: URL,
        fileManager: FileManager,
        now: Date
    ) throws -> [URL] {
        let directory = databaseURL.deletingLastPathComponent()
            .appendingPathComponent("Quarantine", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let stem = databaseURL.deletingPathExtension().lastPathComponent
        let suffix = databaseURL.pathExtension.isEmpty ? "" : ".\(databaseURL.pathExtension)"
        let unique = String(UUID().uuidString.prefix(8)).lowercased()
        let base = "\(stem)-corrupt-\(timestamp(now))-\(unique)\(suffix)"
        var moved: [URL] = []
        for file in files {
            let sidecarSuffix = String(file.path.dropFirst(databaseURL.path.count))
            let destination = directory.appendingPathComponent(base + sidecarSuffix)
            try fileManager.moveItem(at: file, to: destination)
            moved.append(destination)
        }
        return moved
    }

    private static func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }
}
