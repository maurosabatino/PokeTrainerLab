import Foundation

protocol MalieCacheStore {
    func data(for key: MalieCacheKey) throws -> Data?
    func save(_ data: Data, for key: MalieCacheKey) throws
}
