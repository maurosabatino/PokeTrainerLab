import Foundation
import PokeTrainerLabDomain

/// Versioned offline catalog. The generation script validates exact IDs
/// against TCGdex and an independent roster before the bundle is built.
public struct BundledPocketCatalogRepository: PocketCatalogRepository {
    public init() {}

    public func catalog() async throws -> PocketCatalog {
        let result = try await Task.detached(priority: .userInitiated) {
            guard let url = Bundle.module.url(forResource: "pocket-catalog-v1", withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let catalog = try JSONDecoder().decode(PocketCatalog.self, from: Data(contentsOf: url))
            guard catalog.schemaVersion == 1 else { throw CocoaError(.fileReadCorruptFile) }
            return catalog
        }.value
        try Task.checkCancellation()
        return result
    }
}
