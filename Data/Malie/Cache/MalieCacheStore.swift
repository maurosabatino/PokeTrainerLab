import Foundation

protocol MalieCacheStore {
    func data(for key: MalieCacheKey) async throws -> Data?
    func save(_ data: Data, for key: MalieCacheKey) async throws
}
