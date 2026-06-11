import Foundation

enum MalieRemoteError: Error, Equatable {
    case invalidStatusCode(Int)
    case invalidResponse
}
