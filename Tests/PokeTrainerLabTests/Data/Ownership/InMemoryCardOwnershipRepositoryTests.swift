import XCTest
@testable import PokeTrainerLab

final class InMemoryCardOwnershipRepositoryTests: XCTestCase {
    func test_ownerships_returnsInitialOwnershipsSortedByVariantID() async throws {
        let sut = InMemoryCardOwnershipRepository(
            ownerships: [
                CardOwnership(
                    variantID: "variant_2",
                    copiesCount: 1
                ),
                CardOwnership(
                    variantID: "variant_1",
                    copiesCount: 2
                )
            ]
        )

        let ownerships = try await sut.ownerships()

        XCTAssertEqual(
            ownerships.map(\.variantID),
            [
                "variant_1",
                "variant_2"
            ]
        )
    }

    func test_saveAndLoadOwnership() async throws {
        let sut = InMemoryCardOwnershipRepository()

        let ownership = CardOwnership(
            variantID: "variant_1",
            copiesCount: 1
        )

        try await sut.save(ownership)

        let loadedOwnership = try await sut.ownership(
            for: "variant_1"
        )

        XCTAssertEqual(loadedOwnership, ownership)
    }

    func test_saveZeroCopiesRemovesOwnership() async throws {
        let sut = InMemoryCardOwnershipRepository()

        try await sut.save(
            CardOwnership(
                variantID: "variant_1",
                copiesCount: 1
            )
        )

        try await sut.save(
            CardOwnership(
                variantID: "variant_1",
                copiesCount: 0
            )
        )

        let ownership = try await sut.ownership(
            for: "variant_1"
        )

        XCTAssertNil(ownership)
    }

    func test_deleteOwnership_removesOwnership() async throws {
        let sut = InMemoryCardOwnershipRepository(
            ownerships: [
                CardOwnership(
                    variantID: "variant_1",
                    copiesCount: 1
                )
            ]
        )

        try await sut.deleteOwnership(
            for: "variant_1"
        )

        let ownership = try await sut.ownership(
            for: "variant_1"
        )

        XCTAssertNil(ownership)
    }
}
