import Foundation
import PokeTrainerLabDomain

/// The overview reads only the archive index. Opening a set verifies and
/// decodes its own file, never the full 4,700-card digital catalogue.
public struct BundledPocketCatalogRepository: PocketCatalogRepository {
    public init() {}

    public func catalogSummaries() async throws -> PocketCatalog {
        let result = try await Task.detached(priority: .userInitiated) {
            try CatalogArchive.bundled().pocketSummaries()
        }.value
        try Task.checkCancellation()
        return result
    }

    public func set(code: String) async throws -> PocketSet? {
        let result = try await Task.detached(priority: .userInitiated) {
            try CatalogArchive.bundled().pocketSet(code: code)
        }.value
        try Task.checkCancellation()
        return result
    }

    /// Full enumeration remains available for diagnostics and compatibility.
    public func catalog() async throws -> PocketCatalog {
        let result = try await Task.detached(priority: .userInitiated) {
            let archive = try CatalogArchive.bundled()
            let sets = try archive.index.pocket.sets.map { entry in
                guard let set = try archive.pocketSet(code: entry.metadata.code) else {
                    throw CatalogResourceIntegrityError("Missing Pocket set")
                }
                return set
            }
            return PocketCatalog(schemaVersion: 1, sets: sets)
        }.value
        try Task.checkCancellation()
        return result
    }
}
