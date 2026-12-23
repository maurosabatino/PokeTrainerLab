import Foundation
import PokeTrainerLabDomain

extension L10n.Settings {
    enum Audit {
        static let title = String(localized: "catalog.audit.title")
        static let structural = String(localized: "catalog.audit.structural")
        static let online = String(localized: "catalog.audit.online")
        static let loading = String(localized: "catalog.audit.loading")
        static let cancel = String(localized: "catalog.audit.cancel")
        static let failed = String(localized: "catalog.audit.failed")
        static let explanation = String(localized: "catalog.audit.explanation")
        static let sets = String(localized: "catalog.audit.sets")
        static let cards = String(localized: "catalog.audit.cards")
        static let emptySets = String(localized: "catalog.audit.emptySets")
        static let incompleteSets = String(localized: "catalog.audit.incompleteSets")
        static let export = String(localized: "catalog.audit.export")
        static func label(_ status: CatalogArtworkStatus) -> String {
            switch status {
            case .available: String(localized: "catalog.audit.available")
            case .unchecked: String(localized: "catalog.audit.unchecked")
            case .missingReference: String(localized: "catalog.audit.missingReference")
            case .missing: String(localized: "catalog.audit.missing")
            case .invalidImage: String(localized: "catalog.audit.invalidImage")
            case .inconclusive: String(localized: "catalog.audit.inconclusive")
            }
        }
    }
}
