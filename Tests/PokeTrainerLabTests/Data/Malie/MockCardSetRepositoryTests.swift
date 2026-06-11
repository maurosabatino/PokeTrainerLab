import XCTest
@testable import PokeTrainerLab

final class MockCardSetRepositoryTests: XCTestCase {
    func test_sets_loadsLocalizedSetsFromTestBundle() async throws {
        let sut = MockCardSetRepository(
            resourceName: "test-index",
            bundle: Bundle(for: Self.self)
        )

        let sets = try await sut.sets(
            language: CardLanguage(identifier: "it-IT")
        )

        XCTAssertEqual(sets.count, 2)
        XCTAssertEqual(sets.map(\.code), ["me3", "sv8"])
        XCTAssertEqual(sets.map(\.abbreviation), ["MEG", "SSP"])
    }

    func test_sets_returnsEmptyListWhenLanguageIsMissing() async throws {
        let sut = MockCardSetRepository(
            resourceName: "test-index",
            bundle: Bundle(for: Self.self)
        )

        let sets = try await sut.sets(
            language: CardLanguage(identifier: "de-DE")
        )

        XCTAssertEqual(sets, [])
    }
}
