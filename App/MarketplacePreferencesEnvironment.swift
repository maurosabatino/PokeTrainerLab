import Observation
import PokeTrainerLabDomain
import SwiftUI

/// Shared, observable marketplace visibility state: Settings toggles
/// persist through the repository and every screen reading the store
/// (card-detail prices first) updates immediately, without a relaunch
/// or a re-read of UserDefaults.
@Observable
@MainActor
final class MarketplacePreferencesStore {
    private(set) var preferences: MarketplacePreferences

    private let repository: any MarketplacePreferencesRepository

    init(repository: any MarketplacePreferencesRepository) {
        self.repository = repository
        preferences = repository.load()
    }

    func setEnabled(
        _ enabled: Bool,
        for marketplace: MarketplaceSearch,
        in catalog: MarketplaceCatalog
    ) {
        preferences.setEnabled(enabled, for: marketplace, in: catalog)
        repository.save(preferences)
    }

    func setLinkOpening(_ opening: MarketplaceLinkOpening) {
        preferences.linkOpening = opening
        repository.save(preferences)
    }

    func setMinimumCondition(_ condition: MarketplaceMinimumCondition) {
        preferences.minimumCondition = condition
        repository.save(preferences)
    }

    func setLanguage(_ code: String, enabled: Bool) {
        preferences.setLanguage(code, enabled: enabled)
        repository.save(preferences)
    }
}

private struct MarketplacePreferencesStoreKey: EnvironmentKey {
    static let defaultValue: MarketplacePreferencesStore? = nil
}

extension EnvironmentValues {
    var marketplacePreferencesStore: MarketplacePreferencesStore? {
        get { self[MarketplacePreferencesStoreKey.self] }
        set { self[MarketplacePreferencesStoreKey.self] = newValue }
    }
}
