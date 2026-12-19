import Foundation

/// One cached PokéAPI response (raw JSON + when it was fetched).
public struct PokeAPICachedResponse: Sendable, Codable {
    public let fetchedAt: Date
    public let data: Data

    public init(fetchedAt: Date, data: Data) {
        self.fetchedAt = fetchedAt
        self.data = data
    }
}

/// Persistent on-device cache for PokéAPI responses, as a typed
/// protocol so tests inject an in-memory store. PokéAPI's fair-use
/// policy asks clients to cache locally; species data changes at most
/// with a new game generation, so the client treats entries as fresh
/// for months and still serves stale ones when offline.
public protocol PokeAPIResponseCaching: Sendable {
    func cachedResponse(forKey key: String) -> PokeAPICachedResponse?
    func store(_ response: PokeAPICachedResponse, forKey key: String)
}

/// File-backed cache: one small JSON file per resource under
/// Application Support (survives cache purges, unlike Caches).
/// Keys are client-generated ("pokemon-species-6"); anything else is
/// rejected so a key can never escape the cache directory.
public final class FilePokeAPIResponseCache: PokeAPIResponseCaching, @unchecked Sendable {
    private let directory: URL
    private let lock = NSLock()

    public init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Default location: Application Support/PokeTrainerLab/PokeAPICache.
    public convenience init() throws {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true
        )
        try self.init(
            directory: base
                .appendingPathComponent("PokeTrainerLab", isDirectory: true)
                .appendingPathComponent("PokeAPICache", isDirectory: true)
        )
    }

    public func cachedResponse(forKey key: String) -> PokeAPICachedResponse? {
        guard let url = fileURL(forKey: key) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(PokeAPICachedResponse.self, from: data)
    }

    public func store(_ response: PokeAPICachedResponse, forKey key: String) {
        guard let url = fileURL(forKey: key),
              let data = try? JSONEncoder().encode(response) else { return }
        lock.lock()
        defer { lock.unlock() }
        try? data.write(to: url, options: .atomic)
    }

    private func fileURL(forKey key: String) -> URL? {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        guard !key.isEmpty, key.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        return directory.appendingPathComponent(key + ".json")
    }
}

/// In-memory cache for tests and as a fallback if the file cache
/// cannot be created (enrichment still works, just uncached).
public final class InMemoryPokeAPIResponseCache: PokeAPIResponseCaching, @unchecked Sendable {
    private var storage: [String: PokeAPICachedResponse] = [:]
    private let lock = NSLock()

    public init() {}

    public func cachedResponse(forKey key: String) -> PokeAPICachedResponse? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key]
    }

    public func store(_ response: PokeAPICachedResponse, forKey key: String) {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = response
    }
}
