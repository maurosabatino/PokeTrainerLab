import Foundation
import CryptoKit
import PokeTrainerLabDomain

struct TCGLiveArtworkShard: Decodable, Sendable {
    struct Plan: Decodable, Sendable {
        let material: String
        let effect: String
        let foil: Bool
        let etch: Bool
        let finish: String?
        let compositeTexture: String?
    }

    struct SharedComposite: Decodable, Sendable, Equatable {
        let url: URL
        let hash128: String
        let sha256: String
        static let names: Set<String> = ["TEX_SVPokeBall", "TEX_SVMasterBall"]

        func isValid(version: String) -> Bool {
            url.scheme == "https" && url.host == "cdn.studio-prod.pokemon.com"
                && url.user == nil && url.password == nil && url.port == nil
                && url.query == nil && url.fragment == nil
                && url.path.hasPrefix("/rainier/Content/StandaloneOSX/\(version)/")
                && url.lastPathComponent == "shadersbundle"
                && hash128.range(of: "^[a-f0-9]{32}$", options: .regularExpression) != nil
                && sha256.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil
        }
    }

    struct Printing: Decodable, Sendable {
        let asset: String
        let url: URL
        let hash128: String
        let deckLimitID: String
        let archetypeID: String
        let variants: [String: Plan]

        func isValid(version: String) -> Bool {
            url.scheme == "https" && url.host == "cdn.studio-prod.pokemon.com"
                && url.user == nil && url.password == nil && url.port == nil
                && url.query == nil && url.fragment == nil
                && url.path.hasPrefix("/rainier/Content/StandaloneOSX/\(version)/")
                && url.lastPathComponent == asset
                && hash128.range(of: "^[a-f0-9]{32}$", options: .regularExpression) != nil
                && !variants.isEmpty
        }
    }

    let schemaVersion: Int
    let language: String
    let setCode: String
    let gameVersion: String
    let entries: [String: Printing]
    let sharedComposite: SharedComposite?

    static func decode(from archive: CatalogArchive, entry: CatalogArchive.Artwork.Entry) throws -> Self {
        let shard = try JSONDecoder().decode(Self.self, from: archive.data(entry.file))
        guard shard.schemaVersion == 1, shard.language == entry.language, shard.setCode == entry.code,
              shard.entries.count == entry.entryCount,
              shard.sharedComposite?.isValid(version: shard.gameVersion) != false,
              shard.entries.allSatisfy({ base, printing in
                  base.hasPrefix(shard.setCode + "-") && printing.isValid(version: shard.gameVersion)
                      && printing.variants.values.allSatisfy { plan in
                          guard let name = plan.compositeTexture else { return true }
                          return shard.sharedComposite != nil && SharedComposite.names.contains(name) && plan.foil && !plan.etch
                      }
                      && printing.variants.keys
                      .allSatisfy { $0 == base + "_" + shard.language || $0.hasPrefix(base + "_" + shard.language + "__") }
              }) else { throw TCGLiveBundleError.malformed }
        return shard
    }
}

/// Internal URLs are stable image-cache keys, never HTTP endpoints supplied by
/// the card database. Every request is checked against the size/SHA-256 checked
/// catalog shard before the source bundle can be accessed.
public enum TCGLiveMaterialArtwork {
    static let scheme = "ptl-tcgl"
    enum Role: String { case front, whiteplate, etch }
    struct Request: Sendable {
        let printing: TCGLiveArtworkShard.Printing
        let plan: TCGLiveArtworkShard.Plan
        let role: Role
        let sharedComposite: TCGLiveArtworkShard.SharedComposite?
    }

    public static func isReference(_ url: URL) -> Bool {
        url.scheme == scheme
    }

    public static func images(for card: CardSummary) async -> CardImages? {
        guard card.language == .italian, card.sourceProvider == .tcgDex else { return nil }
        return await Task.detached(priority: .utility) {
            guard let shard = try? load(code: card.setCode),
                  let base = card.id.components(separatedBy: "_it-IT").first,
                  let printing = shard.entries[base], printing.deckLimitID == card.identity.deckLimitID,
                  card.identity.archetypeID == nil || printing.archetypeID == card.identity.archetypeID,
                  let plan = printing.variants[card.id], plan.finish == card.foil?.type else { return nil }
            func reference(_ role: Role) -> URL? {
                var parts = URLComponents()
                parts.scheme = scheme
                parts.host = card.setCode
                let variant = role == .front ? "_shared" : card.id
                parts.path = "/\(base)/\(printing.hash128)/\(variant)/\(role.rawValue)"
                return parts.url
            }
            return CardImages(
                front: reference(.front),
                foil: plan.foil ? reference(.whiteplate) : nil,
                etch: plan.etch ? reference(.etch) : nil,
                artworkLanguage: .italian,
                opticalProfile: plan.effect
            )
        }.value
    }

    private static func load(code: String) throws -> TCGLiveArtworkShard {
        let archive = try CatalogArchive.bundled()
        guard let entry = archive.liveArtworkEntry(language: "it-IT", code: code) else {
            throw TCGLiveBundleError.unsupported
        }
        return try TCGLiveArtworkShard.decode(from: archive, entry: entry)
    }

    static func request(_ url: URL) throws -> Request {
        guard isReference(url), let code = url.host, url.query == nil, url.fragment == nil,
              url.user == nil, url.password == nil, url.port == nil else { throw TCGLiveBundleError.malformed }
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count == 4, let role = Role(rawValue: parts[3]) else { throw TCGLiveBundleError.malformed }
        let shard = try load(code: code)
        guard let printing = shard.entries[parts[0]], printing.hash128 == parts[1] else {
            throw TCGLiveBundleError.malformed
        }
        // Every mapped material names the same base front. Use one cache key
        // per printing and keep finish-specific masks under variant IDs.
        if role == .front, parts[2] == "_shared",
           let first = printing.variants.keys.sorted().first, let plan = printing.variants[first]
        {
            return .init(printing: printing, plan: plan, role: role, sharedComposite: shard.sharedComposite)
        }
        guard role != .front, let plan = printing.variants[parts[2]],
              role != .whiteplate || plan.foil, role != .etch || plan.etch
        else {
            throw TCGLiveBundleError.malformed
        }
        return .init(printing: printing, plan: plan, role: role, sharedComposite: shard.sharedComposite)
    }
}

/// Owned by ImagePipeline, not a global singleton. The parent download gate
/// bounds active work; a tiny compressed-texture cache coalesces front/masks.
/// All PNG bytes enter the normal disk LRU, never an additional disk store.
public actor TCGLiveBundleService {
    private struct Pending {
        let id: UUID
        let task: Task<TCGLiveMaterialBundle, Error>
        var waiters: Set<UUID>
    }

    private var pending: [String: Pending] = [:]
    private var recent: [(String, TCGLiveMaterialBundle)] = []
    private let session: URLSession
    private var sharedTask: (reference: TCGLiveArtworkShard.SharedComposite, task: Task<TCGLiveMaterialBundle, Error>)?

    public init() {
        session = BoundedHTTPDownload.ephemeralSession(timeoutForRequest: 10, timeoutForResource: 20)
    }

    public func clear() {
        for entry in pending.values {
            entry.task.cancel()
        }
        pending.removeAll()
        recent.removeAll()
        sharedTask?.task.cancel()
        sharedTask = nil
    }

    public func imageData(for url: URL) async throws -> Data {
        let request = try await Task.detached(priority: .utility) { try TCGLiveMaterialArtwork.request(url) }.value
        try Task.checkCancellation()
        let bundle = try await load(request.printing)
        let name: String?
        var composite: TCGLiveTexture?
        if request.role == .front {
            // Validate the shared artwork identity independently of the finish.
            guard bundle.materials.values.contains(where: { $0.front == request.printing.asset }) else {
                throw TCGLiveBundleError.malformed
            }
            name = request.printing.asset
        } else {
            guard let material = bundle.materials[request.plan.material],
                  material.front == request.printing.asset,
                  Self.matches(effect: material.effect, expected: request.plan.effect),
                  !request.plan.foil || material.whiteprint != nil,
                  !request.plan.etch || material.etch != nil else { throw TCGLiveBundleError.malformed }
            name = request.role == .whiteplate ? material.whiteprint : material.etch
            if let pattern = request.plan.compositeTexture, request.role == .whiteplate {
                guard material.composite == pattern, let reference = request.sharedComposite else {
                    throw TCGLiveBundleError.malformed
                }
                composite = try await sharedPattern(pattern, reference: reference)
            }
        }
        guard let name, let texture = bundle.textures[name] else { throw TCGLiveBundleError.malformed }
        try Task.checkCancellation()
        let selectedComposite = composite
        let decode = Task.detached(priority: .utility) { try TCGLiveTextureDecoder.png(texture, composite: selectedComposite) }
        return try await withTaskCancellationHandler {
            try await decode.value
        } onCancel: { decode.cancel() }
    }

    /// One shared download for both laminate patterns. Retain only the
    /// two selected compressed textures, not the shader bundle or its code.
    private func sharedPattern(_ name: String, reference: TCGLiveArtworkShard.SharedComposite) async throws -> TCGLiveTexture {
        let task: Task<TCGLiveMaterialBundle, Error>
        if let sharedTask, sharedTask.reference == reference {
            task = sharedTask.task
        } else {
            sharedTask?.task.cancel()
            let session = self.session
            task = Task.detached(priority: .utility) {
                let (data, response) = try await BoundedHTTPDownload.data(
                    session: session, request: URLRequest(url: reference.url),
                    maximumBytes: 16 * 1024 * 1024, redirectPolicy: .noRedirectHTTPS
                )
                guard response.statusCode == 200, response.url == reference.url,
                      SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == reference.sha256 else {
                    throw TCGLiveBundleError.malformed
                }
                return try TCGLiveBundleReader.decode(data, selectedTextures: TCGLiveArtworkShard.SharedComposite.names)
            }
            sharedTask = (reference, task)
        }
        do {
            let bundle = try await task.value
            guard let texture = bundle.textures[name] else { throw TCGLiveBundleError.malformed }
            return texture
        } catch {
            if sharedTask?.reference == reference { sharedTask = nil }
            throw error
        }
    }

    /// Published manifests expose both the canonical effect and a shader
    /// family spelling, e.g. HoloFoil_Rainbow_Amplify_J. Normalize only
    /// those observed structural wrappers, not the underlying family.
    static func matches(effect: String, expected: String) -> Bool {
        if effect == expected {
            return true
        }
        var canonical = effect
        if canonical.hasPrefix("HoloFoil_") {
            canonical.removeFirst("HoloFoil_".count)
        }
        if canonical.hasSuffix("_J") {
            canonical.removeLast(2)
        }
        if canonical.hasSuffix("_Amplify") {
            canonical.removeLast("_Amplify".count)
        }
        return canonical == expected
    }

    private func load(_ printing: TCGLiveArtworkShard.Printing) async throws -> TCGLiveMaterialBundle {
        let key = printing.url.absoluteString + "#" + printing.hash128
        if let index = recent.firstIndex(where: { $0.0 == key }) {
            let item = recent.remove(at: index)
            recent.append(item)
            return item.1
        }
        let waiter = UUID()
        let entry: Pending
        if var existing = pending[key] {
            existing.waiters.insert(waiter)
            pending[key] = existing
            entry = existing
        } else {
            let session = session
            let task = Task.detached(priority: .utility) {
                let (data, response) = try await BoundedHTTPDownload.data(
                    session: session, request: URLRequest(url: printing.url),
                    maximumBytes: 16 * 1024 * 1024, redirectPolicy: .noRedirectHTTPS
                )
                guard response.statusCode == 200, response.url == printing.url else {
                    throw TCGLiveBundleError.unsupported
                }
                return try TCGLiveBundleReader.decode(data)
            }
            entry = Pending(id: UUID(), task: task, waiters: [waiter])
            pending[key] = entry
        }
        do {
            let bundle = try await withTaskCancellationHandler {
                try await entry.task.value
            } onCancel: {
                Task { await self.release(key: key, id: entry.id, waiter: waiter) }
            }
            if pending[key]?.id == entry.id {
                pending[key] = nil
                recent.append((key, bundle))
                // At most two bundles and 24 MiB of compressed textures.
                while recent.count > 2 || recent
                    .reduce(0, { $0 + $1.1.textures.values.reduce(0) { $0 + $1.bytes.count } }) > 24 * 1024 * 1024
                {
                    recent.removeFirst()
                }
            }
            try Task.checkCancellation()
            return bundle
        } catch {
            release(key: key, id: entry.id, waiter: waiter)
            throw error
        }
    }

    private func release(key: String, id: UUID, waiter: UUID) {
        guard var entry = pending[key], entry.id == id else { return }
        entry.waiters.remove(waiter)
        if entry.waiters.isEmpty {
            entry.task.cancel()
            pending[key] = nil
        } else {
            pending[key] = entry
        }
    }
}
