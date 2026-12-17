import Foundation
import GRDB

/// Automatic local backup taken immediately before a pending GRDB
/// migration runs on a disk database.
///
/// Why: migrations are the one moment where a bug can damage the only
/// copy of ownership/catalog data, and DEBUG's
/// `eraseDatabaseOnSchemaChange` can mask a broken upgrade locally.
/// The copy is made with SQLite's online backup (via GRDB), so it is
/// consistent even in WAL mode — a plain file copy of the `.sqlite`
/// file could miss the `-wal` sidecar.
///
/// Layout: `Backups/` beside the database file,
/// `pre-migration-<from>-to-<to>-<timestamp>.sqlite`, newest
/// `maxRetainedBackups` kept. Backups are never uploaded anywhere and
/// restoring one is a manual file operation (documented in
/// `Docs/architecture/data-robustness.md`); there is deliberately no
/// automatic restore, which could silently roll back newer data.
///
/// Failure policy: fail closed. If a migration is pending and the
/// backup cannot be written, opening the database throws instead of
/// migrating unprotected. A fresh install (no file, or an empty file)
/// and an up-to-date database take no backup.
enum DatabasePreMigrationBackup {
    static let maxRetainedBackups = 3

    /// Returns the backup URL when one was taken, `nil` when no
    /// migration was pending. Throws when a migration is pending but
    /// the backup failed.
    @discardableResult
    static func backUpIfMigrationPending(
        databaseURL: URL,
        knownMigrations: [String] = AppDatabase.migrationIdentifiers,
        fileManager: FileManager = .default,
        now: Date = Date()
    ) throws -> URL? {
        guard let applied = try appliedMigrations(databaseURL: databaseURL, fileManager: fileManager) else {
            return nil
        }
        let pending = knownMigrations.filter { !applied.contains($0) }
        guard !pending.isEmpty else { return nil }

        let directory = databaseURL.deletingLastPathComponent()
            .appendingPathComponent("Backups", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let from = applied.last ?? "none"
        let to = knownMigrations.last ?? "unknown"
        let destination = directory.appendingPathComponent(
            "pre-migration-\(from)-to-\(to)-\(timestamp(now)).sqlite"
        )
        // Online backup into a fresh database file at the destination.
        let source = try DatabaseQueue(path: databaseURL.path)
        let target = try DatabaseQueue(path: destination.path)
        try source.backup(to: target)
        pruneBackups(in: directory, fileManager: fileManager)
        return destination
    }

    /// Applied migration identifiers in application order, or `nil` when
    /// there is nothing to protect (missing or zero-byte file: a fresh
    /// install, where the migrator creates the schema from scratch).
    /// A non-empty file without `grdb_migrations` is treated as
    /// "nothing applied", so it is backed up before the migrator
    /// touches it rather than assumed fresh.
    private static func appliedMigrations(
        databaseURL: URL,
        fileManager: FileManager
    ) throws -> [String]? {
        guard fileManager.fileExists(atPath: databaseURL.path) else { return nil }
        let attributes = try fileManager.attributesOfItem(atPath: databaseURL.path)
        guard (attributes[.size] as? NSNumber)?.intValue ?? 0 > 0 else { return nil }
        let queue = try DatabaseQueue(path: databaseURL.path)
        return try queue.read { db in
            let hasTable = try Bool.fetchOne(
                db,
                sql: "SELECT EXISTS(SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'grdb_migrations')"
            ) ?? false
            guard hasTable else { return [] }
            return try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY rowid")
        }
    }

    /// Keeps the newest `maxRetainedBackups` pre-migration copies.
    /// Pruning failures are ignored: an extra old backup is harmless,
    /// and failing the open over cleanup would block the migration the
    /// fresh backup just protected.
    private static func pruneBackups(in directory: URL, fileManager: FileManager) {
        guard let files = try? fileManager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        ) else { return }
        // The filename embeds a sortable UTC timestamp, so name order is
        // age order without depending on filesystem timestamp resolution.
        let backups = files
            .filter { $0.lastPathComponent.hasPrefix("pre-migration-") && $0.pathExtension == "sqlite" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for stale in backups.dropFirst(maxRetainedBackups) {
            try? fileManager.removeItem(at: stale)
        }
    }

    private static func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }
}
