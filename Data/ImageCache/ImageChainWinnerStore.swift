import CryptoKit
import Foundation

/// Persistent memory of which candidate won an image fallback chain
/// (set branding: localised logo -> English logo -> symbol -> parent
/// set), so cells and branding prefetch stop re-requesting the dead
/// prefix of the chain on every pass (performance audit 2026-12-19).
///
/// Lightweight by design: one JSON blob in `UserDefaults`, keyed by a
/// fingerprint of the exact ordered candidate list. The fingerprint
/// is the invalidation story for changed inputs — new set metadata
/// or a language switch produces a different chain, hence a
/// different key, and the old entry is simply never read again
/// (bounded by the entry cap below). Time is the other axis: a
/// winner older than `ttl` is forgotten on read, so a localised logo
/// that appears upstream after the English one won is eventually
/// rediscovered by a fresh chain walk. Re-recording the same winner
/// does not refresh its timestamp, or a chain in daily use would
/// never reach the TTL. A winner that fails definitively is
/// forgotten by the pipeline itself (`PTLImagePipeline` extension);
/// clearing the image cache clears this store too.
final class ImageChainWinnerStore: @unchecked Sendable {
    static let defaultsKey = "imageChainWinners.v1"
    /// How long a remembered winner is trusted before the chain is
    /// walked again in declared order. Branding assets appear on
    /// upstream's schedule, not the app's; a month bounds how long a
    /// newly published localised logo can stay undiscovered while
    /// keeping dead-candidate retries to at most one walk per month
    /// per set.
    static let ttl: TimeInterval = 30 * 24 * 60 * 60
    /// Hard bound on remembered chains (a few hundred sets, plus
    /// Pokédex artwork chains): oldest entries are evicted first.
    static let maxEntries = 512

    private struct Record: Codable, Equatable {
        let winner: String
        let recordedAt: Date
    }

    private let defaults: UserDefaults
    private let lock = NSLock()
    /// Decoded once, then kept in memory: a winner lookup happens on
    /// the cell path and must not re-decode the blob per image.
    /// `nil` until first access.
    private var records: [String: Record]?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// The remembered winner for this exact chain, or `nil` when
    /// there is none, it expired, or it is not a member of the chain
    /// (corrupt/tampered blob). Expired and invalid entries are
    /// dropped, not just ignored.
    func winner(for candidates: [URL], now: Date = Date()) -> URL? {
        lock.lock()
        defer { lock.unlock() }
        let key = Self.fingerprint(of: candidates)
        guard let record = load()[key] else { return nil }
        let winner = URL(string: record.winner)
        guard let winner, candidates.contains(winner),
              now.timeIntervalSince(record.recordedAt) < Self.ttl else {
            remove(key)
            return nil
        }
        return winner
    }

    /// Records `winner` for the chain. Recording the winner already
    /// stored is a no-op (see the TTL note above); a changed winner
    /// replaces the entry and restarts its TTL.
    func remember(_ winner: URL, for candidates: [URL], now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        let key = Self.fingerprint(of: candidates)
        var current = load()
        guard current[key]?.winner != winner.absoluteString else { return }
        current[key] = Record(winner: winner.absoluteString, recordedAt: now)
        if current.count > Self.maxEntries {
            let excess = current.count - Self.maxEntries
            let oldest = current.sorted { $0.value.recordedAt < $1.value.recordedAt }
            for (staleKey, _) in oldest.prefix(excess) {
                current.removeValue(forKey: staleKey)
            }
        }
        records = current
        persist(current)
    }

    /// Drops the chain's entry, if any. Forgetting an unremembered
    /// chain writes nothing (the pipeline calls this whenever the
    /// first candidate wins).
    func forget(for candidates: [URL]) {
        lock.lock()
        defer { lock.unlock() }
        remove(Self.fingerprint(of: candidates))
    }

    func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        records = [:]
        defaults.removeObject(forKey: Self.defaultsKey)
    }

    /// Order-sensitive identity of a chain: the same URLs in a
    /// different fallback order are a different chain.
    static func fingerprint(of candidates: [URL]) -> String {
        let joined = candidates.map(\.absoluteString).joined(separator: "\n")
        let hash = SHA256.hash(data: Data(joined.utf8))
        return hash.compactMap { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Storage (call with `lock` held)

    private func load() -> [String: Record] {
        if let records { return records }
        let decoded = defaults.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode([String: Record].self, from: $0) } ?? [:]
        records = decoded
        return decoded
    }

    private func remove(_ key: String) {
        var current = load()
        guard current.removeValue(forKey: key) != nil else { return }
        records = current
        persist(current)
    }

    private func persist(_ current: [String: Record]) {
        if let data = try? JSONEncoder().encode(current) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }
}
