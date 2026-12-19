import PokeTrainerLabDomain
import SwiftUI

private struct PriceWatchRepositoryKey: EnvironmentKey {
    static let defaultValue: (any PriceWatchRepository)? = nil
}

extension EnvironmentValues {
    var priceWatchRepository: (any PriceWatchRepository)? {
        get { self[PriceWatchRepositoryKey.self] }
        set { self[PriceWatchRepositoryKey.self] = newValue }
    }
}
