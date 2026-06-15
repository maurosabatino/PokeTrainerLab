import Foundation

protocol DataCacheStore {
    func data(for key: DataCacheKey) async throws -> Data?
    func save(_ data: Data, for key: DataCacheKey) async throws
}
