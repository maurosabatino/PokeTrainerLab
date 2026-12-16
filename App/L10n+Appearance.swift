import Foundation

extension L10n {
    enum Appearance {
        static let title = String(localized: "appearance.title")
        static let studioDescription = String(localized: "appearance.studioDescription")
        static let albumDescription = String(localized: "appearance.albumDescription")
        static let arenaDescription = String(localized: "appearance.arenaDescription")
        static let studioHome = String(localized: "appearance.studioHome")
        static let albumHome = String(localized: "appearance.albumHome")
        static let arenaHome = String(localized: "appearance.arenaHome")
        static let studioHero = String(localized: "appearance.studioHero")
        static let albumHero = String(localized: "appearance.albumHero")
        static let arenaHero = String(localized: "appearance.arenaHero")
        static let collection = String(localized: "appearance.collection")
        static let yourAlbums = String(localized: "appearance.yourAlbums")
        static let nextDeck = String(localized: "appearance.nextDeck")
        static let startCollection = String(localized: "appearance.startCollection")
        static let startDeck = String(localized: "appearance.startDeck")
        static let explore = String(localized: "appearance.explore")
        static let openDecks = String(localized: "appearance.openDecks")
        static let activeDeck = String(localized: "appearance.activeDeck")
        static let ownedPrintings = String(localized: "appearance.ownedPrintings")
        static let loadedCatalog = String(localized: "appearance.loadedCatalog")
        static let findOrTrade = String(localized: "appearance.findOrTrade")
        static let diagnostics = String(localized: "appearance.diagnostics")
        static func missing(_ count: Int) -> String {
            String(format: String(localized: "appearance.missing"), count)
        }
    }
}
