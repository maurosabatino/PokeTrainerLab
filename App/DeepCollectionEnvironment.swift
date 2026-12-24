import PokeTrainerLabDomain
import SwiftUI

private struct DeepCollectionRepositoryKey: EnvironmentKey {
    static let defaultValue: (any DeepCollectionRepository)? = nil
}

extension EnvironmentValues {
    /// v1.1 deep collection (locations, ledger, price history, sweep
    /// sessions). Nil when the local archive could not be opened:
    /// surfaces then hide the feature instead of faking persistence.
    var deepCollectionRepository: (any DeepCollectionRepository)? {
        get { self[DeepCollectionRepositoryKey.self] }
        set { self[DeepCollectionRepositoryKey.self] = newValue }
    }
}

private struct CardPricingRepositoryKey: EnvironmentKey {
    static let defaultValue: (any CardPricingRepository)? = nil
}

extension EnvironmentValues {
    /// Stored-pricing read access for price-history capture.
    var cardPricingRepository: (any CardPricingRepository)? {
        get { self[CardPricingRepositoryKey.self] }
        set { self[CardPricingRepositoryKey.self] = newValue }
    }
}
