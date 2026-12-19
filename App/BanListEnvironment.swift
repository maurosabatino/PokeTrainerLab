import PokeTrainerLabDomain
import SwiftUI

private struct BanListRepositoryKey: EnvironmentKey {
    static let defaultValue: (any BanListRepository)? = nil
}

extension EnvironmentValues {
    var banListRepository: (any BanListRepository)? {
        get { self[BanListRepositoryKey.self] }
        set { self[BanListRepositoryKey.self] = newValue }
    }
}
