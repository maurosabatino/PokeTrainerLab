import Foundation

struct AddCardsToCollectionUseCase {
    func execute(
        variantIDs: [String],
        repository: CardOwnershipRepository
    ) async throws {
        for variantID in Set(variantIDs) {
            let existingOwnership = try await repository.ownership(
                for: variantID
            )

            let updatedOwnership = CardOwnership(
                variantID: variantID,
                copiesCount: (existingOwnership?.copiesCount ?? 0) + 1
            )

            try await repository.save(updatedOwnership)
        }
    }
}
