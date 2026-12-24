import Foundation

extension L10n {
    enum Appearance {
        static let title = String(localized: "appearance.title")
        static let tapToApply = String(localized: "appearance.tapToApply")
        static func currentTheme(_ name: String) -> String {
            String(format: String(localized: "appearance.currentTheme"), name)
        }

        // Theme catalog names/descriptions/home titles. Adding a theme
        // to the registry means adding its three strings here and in
        // Localizable.xcstrings (see ThemeRegistry.swift).
        static let studioName = String(localized: "appearance.studioName")
        static let albumName = String(localized: "appearance.albumName")
        static let arenaName = String(localized: "appearance.arenaName")
        static let vetroProfondoName = String(localized: "appearance.vetroProfondoName")
        static let editorialeName = String(localized: "appearance.editorialeName")
        static let arcadeName = String(localized: "appearance.arcadeName")
        static let notteHoloName = String(localized: "appearance.notteHoloName")
        static let forestaName = String(localized: "appearance.forestaName")
        static let oceanoName = String(localized: "appearance.oceanoName")
        static let tramontoName = String(localized: "appearance.tramontoName")
        static let studioDescription = String(localized: "appearance.studioDescription")
        static let albumDescription = String(localized: "appearance.albumDescription")
        static let arenaDescription = String(localized: "appearance.arenaDescription")
        static let vetroProfondoDescription = String(localized: "appearance.vetroProfondoDescription")
        static let editorialeDescription = String(localized: "appearance.editorialeDescription")
        static let arcadeDescription = String(localized: "appearance.arcadeDescription")
        static let notteHoloDescription = String(localized: "appearance.notteHoloDescription")
        static let forestaDescription = String(localized: "appearance.forestaDescription")
        static let oceanoDescription = String(localized: "appearance.oceanoDescription")
        static let tramontoDescription = String(localized: "appearance.tramontoDescription")
        static let studioHome = String(localized: "appearance.studioHome")
        static let albumHome = String(localized: "appearance.albumHome")
        static let arenaHome = String(localized: "appearance.arenaHome")
        static let vetroProfondoHome = String(localized: "appearance.vetroProfondoHome")
        static let editorialeHome = String(localized: "appearance.editorialeHome")
        static let arcadeHome = String(localized: "appearance.arcadeHome")
        static let notteHoloHome = String(localized: "appearance.notteHoloHome")
        static let forestaHome = String(localized: "appearance.forestaHome")
        static let oceanoHome = String(localized: "appearance.oceanoHome")
        static let tramontoHome = String(localized: "appearance.tramontoHome")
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
