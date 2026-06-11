import Foundation

struct CardOwnershipStorageEnvelope: Codable, Equatable {
    let version: Int
    let updatedAt: Date
    let ownerships: [CardOwnership]

    init(
        version: Int = 1,
        updatedAt: Date = Date(),
        ownerships: [CardOwnership]
    ) {
        self.version = version
        self.updatedAt = updatedAt
        self.ownerships = ownerships
    }
}
