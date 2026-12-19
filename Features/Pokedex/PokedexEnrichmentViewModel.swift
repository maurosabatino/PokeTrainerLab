import Foundation
import Observation
import PokeTrainerLabDomain

/// Loads PokéAPI enrichment for the opened species only. Failure is a
/// soft state: the detail keeps showing the local TCGDex catalog data
/// (printings, ownership, card images) and says the extra species data
/// is unavailable, e.g. offline with nothing cached yet.
@Observable
@MainActor
final class PokedexEnrichmentViewModel {
    private(set) var enrichment: PokedexSpeciesEnrichment?
    private(set) var isLoading = false
    private(set) var loadFailed = false

    private let dexID: Int
    private let logger: AppLogger?

    init(dexID: Int, logger: AppLogger? = nil) {
        self.dexID = dexID
        self.logger = logger
    }

    /// `repository` arrives from the environment at view time (nil in
    /// previews): without one the section stays hidden entirely.
    func load(repository: (any PokedexEnrichmentRepository)?) async {
        guard let repository, enrichment == nil, !isLoading else { return }
        isLoading = true
        loadFailed = false
        do {
            enrichment = try await repository.enrichment(dexID: dexID)
        } catch PokedexEnrichmentError.cancelled {
            // View disappeared; not a failure state.
        } catch {
            logger?.warning("Pokédex enrichment unavailable for dex \(dexID): \(error)")
            loadFailed = true
        }
        isLoading = false
    }

    func retry(repository: (any PokedexEnrichmentRepository)?) async {
        enrichment = nil
        await load(repository: repository)
    }
}
