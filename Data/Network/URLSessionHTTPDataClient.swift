import Foundation

struct URLSessionHTTPDataClient: HTTPDataClient {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func data(from url: URL) async throws -> Data {
        let response = try await session.data(from: url)

        guard let httpResponse = response.1 as? HTTPURLResponse else {
            return response.0
        }

        guard (200 ..< 300).contains(httpResponse.statusCode) else {
            throw HTTPDataClientError.invalidStatusCode(httpResponse.statusCode)
        }

        return response.0
    }
}
