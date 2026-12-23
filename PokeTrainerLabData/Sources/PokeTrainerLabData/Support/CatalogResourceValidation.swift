import Foundation
import PokeTrainerLabDomain

/// Run on demand from the Mac CLI, tests, or an iOS diagnostic action.
public enum CatalogResourceValidation {
    public static func validateBundledCatalog() throws -> [CatalogResourceManifest] {
        [try CatalogResourceManifest.validateDomainBundle(),
         try CatalogResourceManifest.validate(bundle: .module, expectedBundle: "PokeTrainerLabData")]
    }
}
