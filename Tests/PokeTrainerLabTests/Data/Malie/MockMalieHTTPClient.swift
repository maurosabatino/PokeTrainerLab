import Foundation
@testable import PokeTrainerLab

final class MockHTTPDataClient: HTTPDataClient {
    var result: Result<Data, Error>

    init(result: Result<Data, Error>) {
        self.result = result
    }

    func data(from _: URL) async throws -> Data {
        try result.get()
    }
}
