import Foundation

enum FileCardOwnershipRepositoryError: Error, Equatable {
    case unsupportedVersion(Int)
}
