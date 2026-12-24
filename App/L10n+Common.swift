extension L10n {
    enum Common {
        static let errorTitle = String(localized: "common.error.title")
        static let ok = String(localized: "common.ok")
        static let loading = String(localized: "common.loading")
        static let retry = String(localized: "common.retry")
        static let cancel = String(localized: "common.cancel")
        static let moreActions = String(localized: "common.more_actions")
        static let layoutList = String(localized: "layout.list")
        static let layoutGrid = String(localized: "layout.grid")
        static let done = String(localized: "common.done")
        static let reset = String(localized: "common.reset")
        static let close = String(localized: "common.close")
        static let all = String(localized: "common.all")
        static let view = String(localized: "common.view")
        static let filters = String(localized: "common.filters")
        static let noResultsTitle = String(localized: "common.no_results.title")

        static func noResultsMessage(query: String) -> String {
            String(format: String(localized: "common.no_results.message"), query)
        }

        enum Accessibility {
            static func ownedCopies(name: String, count: Int) -> String {
                String(format: String(localized: "accessibility.card.owned_copies"), name, count)
            }

            static func notOwned(name: String) -> String {
                String(format: String(localized: "accessibility.card.not_owned"), name)
            }

            static let selected = String(localized: "accessibility.card.selected")

            static func removeCopy(title: String) -> String {
                String(format: String(localized: "accessibility.ownership.remove_copy"), title)
            }

            static func addCopy(title: String) -> String {
                String(format: String(localized: "accessibility.ownership.add_copy"), title)
            }
        }

        enum Tab {
            static let home = String(localized: "tab.home")
            static let expansions = String(localized: "tab.expansions")
            static let decks = String(localized: "tab.decks")
            static let search = String(localized: "tab.search")
            static let pokedex = String(localized: "tab.pokedex")
            static let settings = String(localized: "tab.settings")
        }
    }
}
