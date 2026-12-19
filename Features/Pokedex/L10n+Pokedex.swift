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
        static let enrichmentLoading = String(localized: "pokedex.enrichment.loading")
        static let enrichmentRetry = String(localized: "pokedex.enrichment.retry")
        static let enrichmentSource = String(localized: "pokedex.enrichment.source")
        static let enrichmentUnavailableTitle = String(localized: "pokedex.enrichment.unavailable.title")
        static let enrichmentUnavailableDescription =
            String(localized: "pokedex.enrichment.unavailable.description")
        static let descriptionFallbackNote = String(localized: "pokedex.description_fallback_note")
        static let evolutionTitle = String(localized: "pokedex.evolution.title")
        static let evolutionNotInCatalog = String(localized: "pokedex.evolution.not_in_catalog")
        static let varietiesTitle = String(localized: "pokedex.varieties.title")
        static let baseForm = String(localized: "pokedex.base_form")
        static let generationFilterTitle = String(localized: "pokedex.generation_filter.title")
        static let allGenerations = String(localized: "pokedex.generation_filter.all")
        static let generationFilterEmpty = String(localized: "pokedex.generation_filter.empty")
        static let heightTitle = String(localized: "pokedex.height")
        static let weightTitle = String(localized: "pokedex.weight")
        static let statsTitle = String(localized: "pokedex.stats.title")
        static let statsTotal = String(localized: "pokedex.stats.total")

        static func heightValue(meters: Double) -> String {
            String(format: String(localized: "pokedex.height_value"), formattedDecimal(meters))
        }

        static func weightValue(kilograms: Double) -> String {
            String(format: String(localized: "pokedex.weight_value"), formattedDecimal(kilograms))
        }

        /// One decimal in the user's locale ("1,7" it / "1.7" en).
        private static func formattedDecimal(_ value: Double) -> String {
            value.formatted(.number.precision(.fractionLength(1)))
        }

        static func artworkAccessibility(name: String) -> String {
            String(format: String(localized: "pokedex.artwork.accessibility"), name)
        }

        /// Localized base-stat label; unknown slugs fall back to the
        /// title-cased slug, like unknown types.
        static func statName(slug: String) -> String {
            switch slug {
            case "hp": return String(localized: "pokedex.stat.hp")
            case "attack": return String(localized: "pokedex.stat.attack")
            case "defense": return String(localized: "pokedex.stat.defense")
            case "special-attack": return String(localized: "pokedex.stat.special_attack")
            case "special-defense": return String(localized: "pokedex.stat.special_defense")
            case "speed": return String(localized: "pokedex.stat.speed")
            default:
                return slug.split(separator: "-")
                    .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                    .joined(separator: " ")
            }
        }

        static func generation(_ romanNumeral: String) -> String {
            String(format: String(localized: "pokedex.generation"), romanNumeral)
        }

        /// Localized type name for a PokéAPI type slug; unknown slugs
        /// (future types) fall back to the capitalized slug.
        static func typeName(slug: String) -> String {
            switch slug {
            case "normal": return String(localized: "pokedex.type.normal")
            case "fire": return String(localized: "pokedex.type.fire")
            case "water": return String(localized: "pokedex.type.water")
            case "electric": return String(localized: "pokedex.type.electric")
            case "grass": return String(localized: "pokedex.type.grass")
            case "ice": return String(localized: "pokedex.type.ice")
            case "fighting": return String(localized: "pokedex.type.fighting")
            case "poison": return String(localized: "pokedex.type.poison")
            case "ground": return String(localized: "pokedex.type.ground")
            case "flying": return String(localized: "pokedex.type.flying")
            case "psychic": return String(localized: "pokedex.type.psychic")
            case "bug": return String(localized: "pokedex.type.bug")
            case "rock": return String(localized: "pokedex.type.rock")
            case "ghost": return String(localized: "pokedex.type.ghost")
            case "dragon": return String(localized: "pokedex.type.dragon")
            case "dark": return String(localized: "pokedex.type.dark")
            case "steel": return String(localized: "pokedex.type.steel")
            case "fairy": return String(localized: "pokedex.type.fairy")
            default: return slug.prefix(1).uppercased() + slug.dropFirst()
            }
        }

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
