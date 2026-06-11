import XCTest
@testable import PokeTrainerLab

final class UpdateCardOwnershipUseCaseTests: XCTestCase {
    func test_increment_createsOwnershipWhenMissing() async throws {
        let repository = InMemoryCardOwnershipRepository()
        let sut = UpdateCardOwnershipUseCase()

        let ownership = try await sut.increment(
            variantID: "variant_1",
            repository: repository
        )

        XCTAssertEqual(ownership.copiesCount, 1)
    }

    func test_increment_preservesExistingCopies() async throws {
        let repository = InMemoryCardOwnershipRepository(
            ownerships: [
                CardOwnership(
                    variantID: "variant_1",
                    copiesCount: 6
                )
            ]
        )

        let sut = UpdateCardOwnershipUseCase()

        let ownership = try await sut.increment(
            variantID: "variant_1",
            repository: repository
        )

        XCTAssertEqual(ownership.copiesCount, 7)
    }

    func test_decrement_doesNotGoBelowZero() async throws {
        let repository = InMemoryCardOwnershipRepository()
        let sut = UpdateCardOwnershipUseCase()

        let ownership = try await sut.decrement(
            variantID: "variant_1",
            repository: repository
        )

        XCTAssertEqual(ownership.copiesCount, 0)

        let savedOwnership = try await repository.ownership(
            for: "variant_1"
        )

        XCTAssertNil(savedOwnership)
    }

    func test_decrement_removesOwnershipWhenCopiesBecomeZero() async throws {
        let repository = InMemoryCardOwnershipRepository(
            ownerships: [
                CardOwnership(
                    variantID: "variant_1",
                    copiesCount: 1
                )
            ]
        )

        let sut = UpdateCardOwnershipUseCase()

        let ownership = try await sut.decrement(
            variantID: "variant_1",
            repository: repository
        )

        XCTAssertEqual(ownership.copiesCount, 0)

        let savedOwnership = try await repository.ownership(
            for: "variant_1"
        )

        XCTAssertNil(savedOwnership)
    }
}
