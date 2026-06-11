import Foundation

protocol MalieHTTPClient {
    func data(from url: URL) async throws -> Data
}
