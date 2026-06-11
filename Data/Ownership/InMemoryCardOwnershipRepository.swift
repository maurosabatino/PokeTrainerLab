import Foundation

actor InMemoryCardOwnershipRepository: CardOwnershipRepository {
    private var storage: [String: CardOwnership]

    init(
        ownerships: [CardOwnership] = []
    ) {
        storage = Dictionary(
            uniqueKeysWithValues: ownerships.map { ownership in
                (
                    ownership.variantID,
                    ownership
                )
            }
        )
    }

    func ownerships() async throws -> [CardOwnership] {
        storage
            .values
            .sorted { lhs, rhs in
                lhs.variantID < rhs.variantID
            }
    }

    func ownership(for variantID: String) async throws -> CardOwnership? {
        storage[variantID]
    }

    func save(_ ownership: CardOwnership) async throws {
        if ownership.isOwned {
            storage[ownership.variantID] = ownership
        } else {
            storage.removeValue(
                forKey: ownership.variantID
            )
        }
    }

    func deleteOwnership(for variantID: String) async throws {
        storage.removeValue(
            forKey: variantID
        )
    }
}
