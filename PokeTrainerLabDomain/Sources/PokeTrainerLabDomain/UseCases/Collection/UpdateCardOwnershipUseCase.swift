import Foundation

/// Single-variant ownership counter mutations. Counts clamp at zero — calling
/// `decrement` on a missing or zero ownership is a no-op rather than an error.
public struct UpdateCardOwnershipUseCase: Sendable {
    public init() {}

    public func increment(
        variantID: String,
        repository: CardOwnershipRepository
    ) async throws -> CardOwnership {
        let existing = try await repository.ownership(for: variantID) ?? CardOwnership(variantID: variantID)
        let updated = CardOwnership(variantID: variantID, copiesCount: existing.copiesCount + 1)
        try await repository.save(updated)
        return updated
    }

    public func decrement(
        variantID: String,
        repository: CardOwnershipRepository
    ) async throws -> CardOwnership {
        let existing = try await repository.ownership(for: variantID) ?? CardOwnership(variantID: variantID)
        // CardOwnership.init clamps to >= 0 so decrement past zero is safe.
        let updated = CardOwnership(variantID: variantID, copiesCount: existing.copiesCount - 1)
        try await repository.save(updated)
        return updated
    }
}

public struct AddCardsToCollectionUseCase: Sendable {
    public init() {}

    public func execute(
        variantIDs: [String],
        repository: CardOwnershipRepository
    ) async throws {
        for variantID in Set(variantIDs) {
            let existing = try await repository.ownership(for: variantID)
            let updated = CardOwnership(
                variantID: variantID,
                copiesCount: (existing?.copiesCount ?? 0) + 1
            )
            try await repository.save(updated)
        }
    }
}
