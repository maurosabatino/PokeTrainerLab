import Foundation

enum HTTPDataClientError: Error, Equatable {
    case invalidStatusCode(Int)
    case invalidResponse
}
