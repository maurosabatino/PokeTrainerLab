extension L10n {
    enum Common {
        static let errorTitle = String(localized: "common.error.title")
        static let ok = String(localized: "common.ok")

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
            static let collection = String(localized: "tab.collection")
            static let decks = String(localized: "tab.decks")
            static let search = String(localized: "tab.search")
            static let pokedex = String(localized: "tab.pokedex")
            static let settings = String(localized: "tab.settings")
        }
    }
}
