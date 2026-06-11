import Foundation
@testable import PokeTrainerLab

final class InMemoryMalieCacheStore: MalieCacheStore {
    private var storage: [MalieCacheKey: Data] = [:]

    func data(for key: MalieCacheKey) throws -> Data? {
        storage[key]
    }

    func save(_ data: Data, for key: MalieCacheKey) throws {
        storage[key] = data
    }
}
