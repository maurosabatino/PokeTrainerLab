import Foundation

extension L10n {
    enum MyCollection {
        static let title = String(localized: "my_collection.title")
        static let entrySubtitle = String(localized: "my_collection.entry_subtitle")
        static let searchPrompt = String(localized: "my_collection.search_prompt")
        static let loadError = String(localized: "my_collection.load_error")
        static let emptyTitle = String(localized: "my_collection.empty.title")
        static let emptyMessage = String(localized: "my_collection.empty.message")
        static let noResultsTitle = String(localized: "my_collection.no_results.title")
        static let noResultsMessage = String(localized: "my_collection.no_results.message")
        static let featured = String(localized: "my_collection.showcase.featured")
        static let recentAdditions = String(localized: "my_collection.showcase.recent")
        static let nearComplete = String(localized: "my_collection.showcase.near_complete")

        static func setProgress(owned: Int, total: Int) -> String {
            String(format: String(localized: "my_collection.showcase.set_progress"), Int64(owned), Int64(total))
        }

        static let estimatedValue = String(localized: "my_collection.estimated_value")
        static let groupingAccessibility = String(
            localized: "my_collection.grouping.accessibility"
        )
        static let grouped = String(localized: "my_collection.grouping.grouped")
        static let separate = String(localized: "my_collection.grouping.separate")
        static let sortDirection = String(localized: "my_collection.sort.direction")
        static let ascending = String(localized: "my_collection.sort.ascending")
        static let descending = String(localized: "my_collection.sort.descending")

        static func summary(copies: Int, printings: Int) -> String {
            String(
                format: String(localized: "my_collection.summary"),
                Int64(copies), Int64(printings)
            )
        }

        static func results(items: Int, copies: Int) -> String {
            String(
                format: String(localized: "my_collection.results"),
                Int64(items), Int64(copies)
            )
        }

        static func showing(shown: Int, total: Int) -> String {
            String(
                format: String(localized: "my_collection.showing"),
                Int64(shown), Int64(total)
            )
        }

        static func copiesBadge(_ copies: Int) -> String {
            String(format: String(localized: "my_collection.copies_badge"), Int64(copies))
        }

        static func variantsBadge(_ variants: Int) -> String {
            String(
                format: String(localized: "my_collection.variants_badge"),
                Int64(variants)
            )
        }

        static func cardAccessibility(name: String, setLine: String, copies: Int) -> String {
            String(
                format: String(localized: "my_collection.card_accessibility"),
                name, setLine, Int64(copies)
            )
        }

        enum Sort {
            static let price = String(localized: "my_collection.sort.price")
            static let dateAdded = String(localized: "my_collection.sort.date_added")
            static let set = String(localized: "my_collection.sort.set")
            static let name = String(localized: "my_collection.sort.name")
        }

        enum Filter {
            static let set = String(localized: "my_collection.filter.set")
            static let rarity = String(localized: "my_collection.filter.rarity")
            static let cardType = String(localized: "my_collection.filter.card_type")
            static let language = String(localized: "my_collection.filter.language")
            static let finish = String(localized: "my_collection.filter.finish")
            static let copies = String(localized: "my_collection.filter.copies")
            static let price = String(localized: "my_collection.filter.price")
            static let finishRegular = String(localized: "my_collection.filter.finish.regular")
            static let finishFoil = String(localized: "my_collection.filter.finish.foil")
            static let finishReverse = String(localized: "my_collection.filter.finish.reverse")
            static let copiesSingle = String(localized: "my_collection.filter.copies.single")
            static let copiesMultiple = String(localized: "my_collection.filter.copies.multiple")
            static let copiesPlayset = String(localized: "my_collection.filter.copies.playset")
            static let pricePriced = String(localized: "my_collection.filter.price.priced")
            static let priceUnpriced = String(localized: "my_collection.filter.price.unpriced")
            static let priceUnder10 = String(localized: "my_collection.filter.price.under_10")
            static let priceFrom10To50 = String(
                localized: "my_collection.filter.price.from_10_to_50"
            )
            static let priceOver50 = String(localized: "my_collection.filter.price.over_50")
            static let typePokemon = String(localized: "my_collection.filter.type.pokemon")
            static let typeTrainer = String(localized: "my_collection.filter.type.trainer")
            static let typeEnergy = String(localized: "my_collection.filter.type.energy")
            static let typeUnknown = String(localized: "my_collection.filter.type.unknown")
        }
    }
}
