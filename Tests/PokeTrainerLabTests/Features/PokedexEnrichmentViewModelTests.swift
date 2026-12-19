import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

private struct StubEnrichmentRepository: PokedexEnrichmentRepository {
    let result: Result<PokedexSpeciesEnrichment, PokedexEnrichmentError>

    func enrichment(dexID: Int) async throws -> PokedexSpeciesEnrichment {
        try result.get()
    }
}

@MainActor
final class PokedexEnrichmentViewModelTests: XCTestCase {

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

    func test_load_successPublishesEnrichment() async {
        let viewModel = PokedexEnrichmentViewModel(dexID: 6)
        await viewModel.load(repository: StubEnrichmentRepository(result: .success(sampleEnrichment())))
        XCTAssertEqual(viewModel.enrichment?.slug, "charizard")
        XCTAssertFalse(viewModel.loadFailed)
        XCTAssertFalse(viewModel.isLoading)
    }

    func test_load_failureIsSoftStateForOfflineFallback() async {
        let viewModel = PokedexEnrichmentViewModel(dexID: 6)
        await viewModel.load(repository: StubEnrichmentRepository(result: .failure(.network)))
        XCTAssertNil(viewModel.enrichment)
        XCTAssertTrue(viewModel.loadFailed)
    }

    func test_load_withoutRepositoryStaysHidden() async {
        let viewModel = PokedexEnrichmentViewModel(dexID: 6)
        await viewModel.load(repository: nil)
        XCTAssertNil(viewModel.enrichment)
        XCTAssertFalse(viewModel.loadFailed)
        XCTAssertFalse(viewModel.isLoading)
    }

    func test_retry_afterFailureCanSucceed() async {
        let viewModel = PokedexEnrichmentViewModel(dexID: 6)
        await viewModel.load(repository: StubEnrichmentRepository(result: .failure(.network)))
        XCTAssertTrue(viewModel.loadFailed)
        await viewModel.retry(repository: StubEnrichmentRepository(result: .success(sampleEnrichment())))
        XCTAssertEqual(viewModel.enrichment?.slug, "charizard")
        XCTAssertFalse(viewModel.loadFailed)
    }
}
