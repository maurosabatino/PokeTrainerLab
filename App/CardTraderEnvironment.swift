import PokeTrainerLabDomain
import SwiftUI

/// Everything CardTrader BYOK needs, injected once from the composition
/// root: preferences (opt-in/language/condition), the Keychain token
/// store, the API client, and the mapping/quote stores. Constructing
/// it touches neither the Keychain nor the network; both are only used
/// after the user opts in in Settings.
struct CardTraderWorkspace {
    let preferencesRepository: any CardTraderPreferencesRepository
    let tokenStore: any CardTraderTokenStoring
    let provider: any CardTraderProvider
    let mappingStore: any CardTraderMappingStoring
    let quoteCache: any CardTraderQuoteCaching
    let logger: AppLogger
    var identityProvider: (any CardTraderIdentityProviding)? = nil
}

private struct CardTraderWorkspaceKey: EnvironmentKey {
    static let defaultValue: CardTraderWorkspace? = nil
}

extension EnvironmentValues {
    var cardTraderWorkspace: CardTraderWorkspace? {
        get { self[CardTraderWorkspaceKey.self] }
        set { self[CardTraderWorkspaceKey.self] = newValue }
    }
}
