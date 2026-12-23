import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

private struct StubEnrichmentRepository: PokedexEnrichmentRepository {
    let result: Result<PokedexSpeciesEnrichment, PokedexEnrichmentError>

    func enrichment(dexID: Int) async throws -> PokedexSpeciesEnrichment {
        try result.get()
    }
}

@MainActor
@Suite(.serialized)
final class PokedexEnrichmentViewModelTests {
    private func sampleEnrichment() -> PokedexSpeciesEnrichment {
        PokedexSpeciesEnrichment(
            dexID: 6,
            slug: "charizard",
            localizedNames: [PokedexLocalizedText(languageCode: "en", text: "Charizard")],
            genera: [],
            flavorTexts: [],
            generation: 1,
            varieties: [],
            evolutionChain: nil,
            fetchedAt: Date(timeIntervalSince1970: 0)
        )
    }

    @Test
    func test_load_successPublishesEnrichment() async {
        let viewModel = PokedexEnrichmentViewModel(dexID: 6)
        await viewModel.load(repository: StubEnrichmentRepository(result: .success(sampleEnrichment())))
        #expect((viewModel.enrichment?.slug) == "charizard")
        #expect(!(viewModel.loadFailed))
        #expect(!(viewModel.isLoading))
    }

    @Test
    func test_load_failureIsSoftStateForOfflineFallback() async {
        let viewModel = PokedexEnrichmentViewModel(dexID: 6)
        await viewModel.load(repository: StubEnrichmentRepository(result: .failure(.network)))
        #expect((viewModel.enrichment) == nil)
        #expect(viewModel.loadFailed)
    }

    @Test
    func test_load_withoutRepositoryStaysHidden() async {
        let viewModel = PokedexEnrichmentViewModel(dexID: 6)
        await viewModel.load(repository: nil)
        #expect((viewModel.enrichment) == nil)
        #expect(!(viewModel.loadFailed))
        #expect(!(viewModel.isLoading))
    }

    @Test
    func test_retry_afterFailureCanSucceed() async {
        let viewModel = PokedexEnrichmentViewModel(dexID: 6)
        await viewModel.load(repository: StubEnrichmentRepository(result: .failure(.network)))
        #expect(viewModel.loadFailed)
        await viewModel.retry(repository: StubEnrichmentRepository(result: .success(sampleEnrichment())))
        #expect((viewModel.enrichment?.slug) == "charizard")
        #expect(!(viewModel.loadFailed))
    }
}
