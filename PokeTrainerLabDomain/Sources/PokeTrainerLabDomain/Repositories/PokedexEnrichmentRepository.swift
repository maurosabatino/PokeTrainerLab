import Foundation

/// On-demand PokéAPI enrichment for one Pokédex species.
///
/// Implementations fetch only the opened species (species + its
/// varieties + its evolution chain), cache aggressively on device, and
/// fall back to the cached copy when offline. The Pokédex itself stays
/// fully usable from the local TCGDex catalog when this fails.
public protocol PokedexEnrichmentRepository: Sendable {
    func enrichment(dexID: Int) async throws -> PokedexSpeciesEnrichment
}

public enum PokedexEnrichmentError: Error, Sendable, Equatable {
    case invalidDexID
    case notFound
    case network
    case rateLimited(retryAfterSeconds: Int?)
    case server(statusCode: Int)
    case invalidResponse
    case cancelled
}
