import PokeTrainerLabDomain
import SwiftUI

/// PokéAPI enrichment for the Pokédex species detail, injected once
/// from the composition root so every entry point (Pokédex tab, card
/// detail "view in Pokédex", evolution links) shares one client and
/// one on-device cache. Constructing it touches no network: requests
/// happen only when a species detail opens. Nil in previews, where
/// the enrichment section stays hidden.
private struct PokedexEnrichmentRepositoryKey: EnvironmentKey {
    static let defaultValue: (any PokedexEnrichmentRepository)? = nil
}

extension EnvironmentValues {
    var pokedexEnrichmentRepository: (any PokedexEnrichmentRepository)? {
        get { self[PokedexEnrichmentRepositoryKey.self] }
        set { self[PokedexEnrichmentRepositoryKey.self] = newValue }
    }
}
