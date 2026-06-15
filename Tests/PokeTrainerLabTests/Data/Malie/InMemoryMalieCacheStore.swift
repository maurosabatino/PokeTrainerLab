import Foundation
@testable import PokeTrainerLab

final class InMemoryDataCacheStore: DataCacheStore {
    private var storage: [DataCacheKey: Data] = [:]

    func data(for key: DataCacheKey) throws -> Data? {
        storage[key]
    }

    func save(_ data: Data, for key: DataCacheKey) throws {
        storage[key] = data
    }
}
