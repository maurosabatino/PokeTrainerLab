import PokeTrainerLabDomain
import SwiftUI

private struct CardPricingProviderKey: EnvironmentKey {
    static let defaultValue: (any CardPricingProvider)? = nil
}

extension EnvironmentValues {
    var cardPricingProvider: (any CardPricingProvider)? {
        get { self[CardPricingProviderKey.self] }
        set { self[CardPricingProviderKey.self] = newValue }
    }
}
