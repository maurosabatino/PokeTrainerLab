extension L10n {
    enum Search {
        static let idleDescription = String(localized: "search.idle_description")
        static let loadError = String(localized: "search.load_error")
        static let formatTitle = String(localized: "search.format.title")
        static let formatAll = String(localized: "search.format.all")
        static let formatStandard = String(localized: "search.format.standard")
        static let formatExpanded = String(localized: "search.format.expanded")
        static let expansionsTitle = String(localized: "search.expansions_title")
        static let filtersAccessibility = String(localized: "search.accessibility.filters")

        static func filtersActiveAccessibility(count: Int) -> String {
            String(
                format: String(localized: "search.accessibility.filters_active"),
                Int64(count)
            )
        }
    }
}
