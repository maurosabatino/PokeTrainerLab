import Foundation

struct UpdateCardOwnershipUseCase {
    func increment(
        variantID: String,
        repository: CardOwnershipRepository
    ) async throws -> CardOwnership {
        let ownership = try await repository.ownership(
            for: variantID
        ) ?? CardOwnership(
            variantID: variantID
        )

        let updatedOwnership = CardOwnership(
            variantID: variantID,
            copiesCount: ownership.copiesCount + 1
        )

        try await repository.save(updatedOwnership)

        return updatedOwnership
    }

    func decrement(
        variantID: String,
        repository: CardOwnershipRepository
    ) async throws -> CardOwnership {
        let ownership = try await repository.ownership(
            for: variantID
        ) ?? CardOwnership(
            variantID: variantID
        )

        let updatedOwnership = CardOwnership(
            variantID: variantID,
            copiesCount: ownership.copiesCount - 1
        )

        try await repository.save(updatedOwnership)

        return updatedOwnership
    }
}
