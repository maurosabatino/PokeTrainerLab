import PokeTrainerLabDomain
import SwiftUI

private struct UserProfileRepositoryKey: EnvironmentKey {
    static let defaultValue: (any UserProfileRepository)? = nil
}

extension EnvironmentValues {
    /// Player profile access for screens that only read/update the
    /// Play! identity (official deck list export) without owning the
    /// whole settings dependency graph.
    var userProfileRepository: (any UserProfileRepository)? {
        get { self[UserProfileRepositoryKey.self] }
        set { self[UserProfileRepositoryKey.self] = newValue }
    }
}
