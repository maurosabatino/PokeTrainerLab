import Foundation

extension L10n {
    enum Pokedex {
        static let title = String(localized: "pokedex.title")
        static let searchPrompt = String(localized: "pokedex.search_prompt")
        static let loadError = String(localized: "pokedex.load_error")
        static let loading = String(localized: "pokedex.loading")
        static let emptyTitle = String(localized: "pokedex.empty.title")
        static let emptyDescription = String(localized: "pokedex.empty.description")
        static let speciesUnavailableTitle = String(localized: "pokedex.species_unavailable.title")
        static let speciesUnavailableDescription = String(localized: "pokedex.species_unavailable.description")
        static let printingsTitle = String(localized: "pokedex.printings_title")
        static let notOwned = String(localized: "pokedex.not_owned")
        static let viewInPokedex = String(localized: "pokedex.view_in_pokedex")
        static let dexNumberUnknown = String(localized: "pokedex.dex_number_unknown")

        static func printingsCount(_ count: Int) -> String {
            String(format: String(localized: "pokedex.printings_count"), count)
        }

        static func ownedSummary(ownedPrintings: Int, totalPrintings: Int, copies: Int) -> String {
            String(
                format: String(localized: "pokedex.owned_summary"),
                ownedPrintings,
                totalPrintings,
                copies
            )
        }

        static func variantsCount(_ count: Int) -> String {
            String(format: String(localized: "pokedex.variants_count"), count)
        }

        static func missingDexNote(_ count: Int) -> String {
            String(format: String(localized: "pokedex.missing_dex_note"), count)
        }

        /// "#0025" — zero-padded to four digits, longer numbers untouched.
        static func dexNumberLabel(_ dexID: Int) -> String {
            "#" + String(format: "%04d", dexID)
        }
    }
}
