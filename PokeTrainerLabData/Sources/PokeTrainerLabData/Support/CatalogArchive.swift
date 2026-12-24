import CryptoKit
import Foundation
import PokeTrainerLabDomain

/// The immutable shared bundle index. Files are resolved by exact catalog
/// identity, and their bytes are checked before decoding. No network or user DB.
struct CatalogArchive: Sendable {
    struct File: Codable, Hashable, Sendable {
        let path: String
        let size: Int
        let sha256: String
    }
    struct Paper: Decodable, Sendable {
        struct Entry: Decodable, Sendable {
            let language: String
            let code: String
            let cardCount: Int
            let file: File
        }
        let manifest: File
        let series: File
        let setCount: Int
        let cardCount: Int
        let sets: [Entry]
    }
    struct Artwork: Decodable, Sendable {
        struct Entry: Decodable, Sendable {
            let language: String
            let code: String
            let entryCount: Int
            let file: File
        }
        let sets: [Entry]
    }
    struct Pocket: Decodable, Sendable {
        struct Entry: Decodable, Sendable {
            struct Metadata: Decodable, Sendable {
                let code: String
                let series: String
                let name: String
                let englishName: String
                let releaseDate: String
                let localizedLogo: URL?
                let englishLogo: URL?
                func summary(count: Int) -> PocketSet {
                    PocketSet(code: code, series: series, name: name, englishName: englishName, releaseDate: releaseDate,
                              localizedLogo: localizedLogo, englishLogo: englishLogo, cards: [], declaredCardCount: count)
                }
                func matches(_ set: PocketSet) -> Bool {
                    code == set.code && series == set.series && name == set.name && englishName == set.englishName
                        && releaseDate == set.releaseDate && localizedLogo == set.localizedLogo && englishLogo == set.englishLogo
                }
            }
            let metadata: Metadata
            let cardCount: Int
            let file: File
        }
        let schemaVersion: Int
        let sets: [Entry]
    }
    struct Index: Decodable, Sendable {
        let schemaVersion: Int
        let completeGlobalCatalog: Bool
        let revision: String
        let paper: Paper
        let artwork: Artwork
        let pocket: Pocket
        let printingCorrections: [Artwork.Entry]?
        let liveArtwork: [Artwork.Entry]?
    }
    let root: URL
    let index: Index
    private let artworkIndex: [String: Artwork.Entry]
    private let pocketIndex: [String: Pocket.Entry]
    private let correctionsIndex: [String: Artwork.Entry]
    private let liveIndex: [String: Artwork.Entry]

    private static let packaged: Result<Self, Error> = Result {
        guard let root = Bundle.module.url(forResource: "Catalog", withExtension: nil) else {
            throw CatalogResourceIntegrityError("Missing bundled Catalog")
        }
        return try Self(root: root)
    }
    static func bundled() throws -> Self { try packaged.get() }

    static func setPath(language: String, code: String) throws -> String {
        try validateComponent(language); try validateComponent(code)
        return language == "ja-JP" ? "japanese/sets/\(code).json" : "international/\(language)/sets/\(code).json"
    }
    private static func validateComponent(_ component: String) throws {
        guard component != ".", component != "..",
              component.range(of: "^[A-Za-z0-9._+\\-]+$", options: .regularExpression) != nil else {
            throw CatalogResourceIntegrityError("Invalid catalog path component")
        }
    }
    private static func key(language: String, code: String) -> String { "\(language)|\(code)" }

    init(root: URL) throws {
        self.root = root
        index = try JSONDecoder().decode(Index.self, from: Data(contentsOf: root.appendingPathComponent("index.json")))
        guard index.schemaVersion == 1, !index.completeGlobalCatalog,
              index.revision.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil,
              index.paper.manifest.path == "paper/snapshot-manifest-v1.json", index.paper.series.path == "paper/series.json",
              index.pocket.schemaVersion == 1 else { throw CatalogResourceIntegrityError("Unsupported catalog index") }
        var paths = Set([index.paper.manifest.path, index.paper.series.path])
        var art: [String: Artwork.Entry] = [:]
        for entry in index.artwork.sets {
            guard entry.file.path == "artwork/" + (try Self.setPath(language: entry.language, code: entry.code)),
                  entry.entryCount >= 0, paths.insert(entry.file.path).inserted,
                  art.updateValue(entry, forKey: Self.key(language: entry.language, code: entry.code)) == nil else {
                throw CatalogResourceIntegrityError("Duplicate/invalid artwork shard")
            }
        }
        artworkIndex = art
        var corrections: [String: Artwork.Entry] = [:]
        for entry in index.printingCorrections ?? [] {
            guard entry.file.path == "printing-corrections/" + (try Self.setPath(language: entry.language, code: entry.code)),
                  entry.entryCount > 0, paths.insert(entry.file.path).inserted,
                  corrections.updateValue(entry, forKey: Self.key(language: entry.language, code: entry.code)) == nil else {
                throw CatalogResourceIntegrityError("Duplicate/invalid printing correction shard")
            }
        }
        correctionsIndex = corrections
        var live: [String: Artwork.Entry] = [:]
        for entry in index.liveArtwork ?? [] {
            guard entry.file.path == "live-artwork/" + (try Self.setPath(language: entry.language, code: entry.code)),
                  entry.entryCount > 0, paths.insert(entry.file.path).inserted,
                  live.updateValue(entry, forKey: Self.key(language: entry.language, code: entry.code)) == nil else {
                throw CatalogResourceIntegrityError("Duplicate/invalid Live artwork shard")
            }
        }
        liveIndex = live
        var paperKeys = Set<String>()
        for entry in index.paper.sets {
            guard entry.file.path == "paper/" + (try Self.setPath(language: entry.language, code: entry.code)),
                  entry.cardCount >= 0, paths.insert(entry.file.path).inserted,
                  paperKeys.insert(Self.key(language: entry.language, code: entry.code)).inserted else {
                throw CatalogResourceIntegrityError("Duplicate/invalid paper shard")
            }
        }
        var pocket: [String: Pocket.Entry] = [:]
        for entry in index.pocket.sets {
            try Self.validateComponent(entry.metadata.code)
            guard entry.file.path == "pocket/sets/\(entry.metadata.code).json", entry.cardCount >= 0,
                  paths.insert(entry.file.path).inserted, pocket.updateValue(entry, forKey: entry.metadata.code) == nil else {
                throw CatalogResourceIntegrityError("Duplicate/invalid Pocket shard")
            }
        }
        pocketIndex = pocket
        guard index.paper.sets.reduce(0, { $0 + $1.cardCount }) == index.paper.cardCount else {
            throw CatalogResourceIntegrityError("Catalog aggregate mismatch")
        }
    }

    func data(_ file: File) throws -> Data {
        let components = file.path.split(separator: "/", omittingEmptySubsequences: false)
        var url = root
        for component in components {
            try Self.validateComponent(String(component))
            url.appendPathComponent(String(component))
            let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { throw CatalogResourceIntegrityError("Unexpected catalog symbolic link") }
        }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, file.size > 0, values.fileSize == file.size else {
            throw CatalogResourceIntegrityError("Invalid catalog shard size: \(file.path)")
        }
        let bytes = try Data(contentsOf: url)
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        guard bytes.count == file.size, digest == file.sha256 else {
            throw CatalogResourceIntegrityError("Catalog shard hash mismatch: \(file.path)")
        }
        return bytes
    }
    func paperRoot() throws -> URL {
        _ = try data(index.paper.manifest)
        return root.appendingPathComponent("paper", isDirectory: true)
    }
    func artworkEntry(language: String, code: String) -> Artwork.Entry? {
        artworkIndex[Self.key(language: language, code: code)]
    }
    func printingCorrectionEntry(language: String, code: String) -> Artwork.Entry? {
        correctionsIndex[Self.key(language: language, code: code)]
    }
    func liveArtworkEntry(language: String, code: String) -> Artwork.Entry? {
        liveIndex[Self.key(language: language, code: code)]
    }
    func pocketSummaries() -> PocketCatalog {
        PocketCatalog(schemaVersion: 1, sets: index.pocket.sets.map { $0.metadata.summary(count: $0.cardCount) })
    }
    func pocketSet(code: String) throws -> PocketSet? {
        guard let entry = pocketIndex[code] else { return nil }
        let set = try JSONDecoder().decode(PocketSet.self, from: data(entry.file))
        guard entry.metadata.matches(set), set.cards.count == entry.cardCount,
              Set(set.cards.map(\.number)).count == set.cards.count else {
            throw CatalogResourceIntegrityError("Pocket shard identity/count mismatch")
        }
        return set
    }
    func validate() throws {
        let files = [index.paper.manifest, index.paper.series] + index.paper.sets.map(\.file)
            + index.artwork.sets.map(\.file) + index.pocket.sets.map(\.file) + (index.printingCorrections ?? []).map(\.file) + (index.liveArtwork ?? []).map(\.file)
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        var actual = Set<String>()
        while let url = enumerator?.nextObject() as? URL {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { throw CatalogResourceIntegrityError("Unexpected catalog symbolic link") }
            if values.isRegularFile == true {
                let base = root.resolvingSymlinksInPath().path + "/"
                let path = url.resolvingSymlinksInPath().path
                guard path.hasPrefix(base) else { throw CatalogResourceIntegrityError("File outside catalog root") }
                actual.insert(String(path.dropFirst(base.count)))
            }
        }
        guard actual == Set(files.map(\.path) + ["index.json"]) else {
            throw CatalogResourceIntegrityError("Missing/unlisted archive file")
        }
        for file in files { try Task.checkCancellation(); _ = try data(file) }
        for entry in index.artwork.sets { _ = try CatalogArtworkShard.decode(from: self, entry: entry) }
        for entry in index.printingCorrections ?? [] { _ = try PrintingFinishCorrectionShard.decode(from: self, entry: entry) }
        for entry in index.liveArtwork ?? [] { _ = try TCGLiveArtworkShard.decode(from: self, entry: entry) }
        for entry in index.pocket.sets { _ = try pocketSet(code: entry.metadata.code) }
    }
}

/// The original full lookup keys are retained in each shard, so alias and
/// exact-printing semantics do not change when moving to a partitioned bundle.
struct CatalogArtworkShard: Decodable, Sendable {
    let schemaVersion: Int
    let language: String
    let setCode: String
    let cards: [String: [String]]
    let branding: [String: [String]]
    let printings: [String: [String]]
    let englishEntries: [String: String]
    let numericAliases: [String: String]
    let ambiguousNumericKeys: Set<String>
    let localizedEntries: [String: String]

    static func decode(from archive: CatalogArchive, entry: CatalogArchive.Artwork.Entry) throws -> Self {
        let shard = try JSONDecoder().decode(Self.self, from: archive.data(entry.file))
        let count = shard.cards.count + shard.branding.count + shard.printings.count + shard.englishEntries.count
            + shard.numericAliases.count + shard.ambiguousNumericKeys.count + shard.localizedEntries.count
        guard shard.schemaVersion == 1, shard.language == entry.language, shard.setCode == entry.code, count == entry.entryCount else {
            throw CatalogResourceIntegrityError("Artwork shard identity/count mismatch")
        }
        return shard
    }

    static func lookupSet(for key: String) -> String? {
        guard let separator = key.lastIndex(of: "-"), separator != key.startIndex else { return nil }
        return String(key[..<separator])
    }
}

/// NSCache is thread-safe; only the cache miss path is serialized. All shards
/// are tiny versus the old whole-catalog decode, and the bounded cache avoids
/// repeated IO when a grid or global search maps many cards in the same set.
final class CatalogArtworkStore: @unchecked Sendable {
    private final class Box: NSObject {
        let value: CatalogArtworkShard
        init(_ value: CatalogArtworkShard) { self.value = value }
    }
    static let shared = CatalogArtworkStore()
    private let cache = NSCache<NSString, Box>()
    private let lock = NSLock()
    private init() {
        cache.countLimit = 512
        cache.totalCostLimit = 8 * 1024 * 1024
    }
    func shard(language: String, code: String) -> CatalogArtworkShard? {
        guard let archive = try? CatalogArchive.bundled(),
              let entry = archive.artworkEntry(language: language, code: code) else { return nil }
        let key = entry.file.path as NSString
        if let hit = cache.object(forKey: key) { return hit.value }
        lock.lock(); defer { lock.unlock() }
        if let hit = cache.object(forKey: key) { return hit.value }
        guard let decoded = try? CatalogArtworkShard.decode(from: archive, entry: entry) else { return nil }
        cache.setObject(Box(decoded), forKey: key, cost: entry.file.size)
        return decoded
    }
}
