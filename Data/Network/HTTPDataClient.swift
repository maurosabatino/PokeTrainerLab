import Foundation

protocol HTTPDataClient {
    func data(from url: URL) async throws -> Data
}
