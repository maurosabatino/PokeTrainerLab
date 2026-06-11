import XCTest
@testable import PokeTrainerLab

final class AddCardsToCollectionUseCaseTests: XCTestCase {
    func test_execute_addsOneCopyForNewOwnership() async throws {
        let repository = InMemoryCardOwnershipRepository()
        let sut = AddCardsToCollectionUseCase()

        try await sut.execute(
            variantIDs: [
                "variant_1"
            ],
            repository: repository
        )

        let ownership = try await repository.ownership(
            for: "variant_1"
        )

        XCTAssertEqual(ownership?.copiesCount, 1)
    }

    func test_execute_incrementsExistingCopies() async throws {
        let repository = InMemoryCardOwnershipRepository(
            ownerships: [
                CardOwnership(
                    variantID: "variant_1",
                    copiesCount: 2
                )
            ]
        )

        let sut = AddCardsToCollectionUseCase()

        try await sut.execute(
            variantIDs: [
                "variant_1"
            ],
            repository: repository
        )

        let ownership = try await repository.ownership(
            for: "variant_1"
        )

        XCTAssertEqual(ownership?.copiesCount, 3)
    }

    func test_execute_deduplicatesVariantIDsWithinSameOperation() async throws {
        let repository = InMemoryCardOwnershipRepository()
        let sut = AddCardsToCollectionUseCase()

        try await sut.execute(
            variantIDs: [
                "variant_1",
                "variant_1",
                "variant_1"
            ],
            repository: repository
        )

        let ownership = try await repository.ownership(
            for: "variant_1"
        )

        XCTAssertEqual(ownership?.copiesCount, 1)
    }
}
