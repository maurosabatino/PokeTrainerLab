import Foundation
import XCTest
@testable import PokeTrainerLabDomain

/// Performance regression net for the catalog-sized Domain paths: search
/// index build, card filtering, Pokédex build/filter. Data is synthetic
/// and deterministic (fixed names/dex IDs, no clock, no network), sized
/// like a multi-language offline catalog rather than a single set.
///
/// These use `measure` without a committed baseline: they record timings
/// in the test report so a slowdown is visible when comparing runs, but
/// they never fail on a slow CI machine. Set a baseline in Xcode
/// (Test navigator > performance test > Set Baseline) on a known machine
/// if a hard gate is ever wanted. Correctness of the same paths is
/// covered by the functional tests beside this file.
final class DomainPerformanceTests: XCTestCase {
    /// 6,000 cards across 1,025 species, deterministic by construction.
    private func makeCatalog(count: Int = 6_000) -> [PokemonCard] {
        (0 ..< count).map { index in
            var config = TestCardFactory.Config()
            config.id = "set\(index / 200)-\(index % 200)"
            config.name = "Species\(index % 1_025) ex"
            config.setCode = "set\(index / 200)"
            config.collectorNumberFull = "\(index % 200 + 1)/200"
            config.collectorNumberNumerator = "\(index % 200 + 1)"
            config.dexIDs = [index % 1_025 + 1]
            return TestCardFactory.make(config)
        }
    }

    func test_performance_buildSearchIndex_catalogSized() {
        let cards = makeCatalog()
        let useCase = BuildCardSearchIndexUseCase()
        measure {
            let index = useCase.execute(cards: cards)
            XCTAssertEqual(index.count, cards.count)
        }
    }

    func test_performance_filterCards_queryAndType() {
        let cards = makeCatalog()
        let index = BuildCardSearchIndexUseCase().execute(cards: cards)
        let useCase = FilterCardsUseCase()
        let filter = CardFilter(query: "species42", cardTypes: [.pokemon])
        measure {
            let results = useCase.execute(cards: cards, index: index, filter: filter)
            XCTAssertFalse(results.isEmpty)
        }
    }

    func test_performance_buildPokedex_catalogSized() {
        let cards = makeCatalog()
        let useCase = BuildPokedexUseCase()
        measure {
            let catalog = useCase.execute(BuildPokedexUseCase.Input(cards: cards))
            XCTAssertEqual(catalog.species.count, 1_025)
        }
    }

    func test_performance_filterPokedexSpecies_byName() {
        let catalog = BuildPokedexUseCase().execute(
            BuildPokedexUseCase.Input(cards: makeCatalog())
        )
        let useCase = FilterPokedexSpeciesUseCase()
        measure {
            let results = useCase.execute(
                FilterPokedexSpeciesUseCase.Input(species: catalog.species, query: "species42")
            )
            XCTAssertFalse(results.isEmpty)
        }
    }
}
