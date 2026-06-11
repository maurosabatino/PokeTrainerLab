import Foundation

protocol CardOwnershipRepository {
    func ownerships() async throws -> [CardOwnership]
    func ownership(for variantID: String) async throws -> CardOwnership?
    func save(_ ownership: CardOwnership) async throws
    func deleteOwnership(for variantID: String) async throws
}
