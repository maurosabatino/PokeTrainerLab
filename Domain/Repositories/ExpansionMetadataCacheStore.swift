import Foundation

protocol ExpansionMetadataCacheStore {
    func metadata(for set: CardSet) async throws -> ExpansionComputedMetadata?
    func save(_ metadata: ExpansionComputedMetadata, for set: CardSet) async throws
}
