import Foundation

extension L10n {
    enum CardScanner {
        static let title = String(localized: "scanner.title")
        static let entry = String(localized: "scanner.entry")
        static let hint = String(localized: "scanner.hint")
        static let close = String(localized: "scanner.close")
        static let unavailableTitle = String(localized: "scanner.unavailable.title")
        static let unavailableDescription = String(localized: "scanner.unavailable.description")
        static let deniedTitle = String(localized: "scanner.denied.title")
        static let deniedDescription = String(localized: "scanner.denied.description")
        static let openSettings = String(localized: "scanner.open_settings")
        static let manualTitle = String(localized: "scanner.manual.title")
        static let manualPlaceholder = String(localized: "scanner.manual.placeholder")
        static let manualSearch = String(localized: "scanner.manual.search")
        static let manualNoResults = String(localized: "scanner.manual.no_results")
        static let useCandidate = String(localized: "scanner.candidate.use")
        static let confirmTitle = String(localized: "scanner.confirm.title")
        static let confirmDescription = String(localized: "scanner.confirm.description")
        static let addToCollection = String(localized: "scanner.add_collection")
        static let chooseDeck = String(localized: "scanner.choose_deck")
        static let noDecks = String(localized: "scanner.no_decks")
        static let resume = String(localized: "scanner.resume")
        static let copyLimit = String(localized: "scanner.copy_limit")
        static let saveError = String(localized: "scanner.save_error")
        static let loadError = String(localized: "scanner.load_error")
        static let confidenceCode = String(localized: "scanner.confidence.code")
        static let confidenceNumberName = String(localized: "scanner.confidence.number_name")
        static let confidenceNameOnly = String(localized: "scanner.confidence.name_only")

        static func addedToCollection(cardName: String) -> String {
            String(format: String(localized: "scanner.added_collection"), cardName)
        }

        static func addedToDeck(cardName: String, deckName: String) -> String {
            String(format: String(localized: "scanner.added_deck"), cardName, deckName)
        }

        static func addToDeck(deckName: String) -> String {
            String(format: String(localized: "scanner.add_deck"), deckName)
        }
    }
}
