import PokeTrainerLabDesignSystem

/// Localized catalog copy for each theme. The DesignSystem registry
/// owns tokens/radii/icon; names and descriptions are app copy, so
/// they live here next to `L10n.Appearance`.
extension AppTheme {
    var localizedName: String {
        switch self {
        case .studio: L10n.Appearance.studioName
        case .album: L10n.Appearance.albumName
        case .arena: L10n.Appearance.arenaName
        case .vetroProfondo: L10n.Appearance.vetroProfondoName
        case .editoriale: L10n.Appearance.editorialeName
        case .arcade: L10n.Appearance.arcadeName
        case .notteHolo: L10n.Appearance.notteHoloName
        case .foresta: L10n.Appearance.forestaName
        case .oceano: L10n.Appearance.oceanoName
        case .tramonto: L10n.Appearance.tramontoName
        }
    }

    var description: String {
        switch self {
        case .studio: L10n.Appearance.studioDescription
        case .album: L10n.Appearance.albumDescription
        case .arena: L10n.Appearance.arenaDescription
        case .vetroProfondo: L10n.Appearance.vetroProfondoDescription
        case .editoriale: L10n.Appearance.editorialeDescription
        case .arcade: L10n.Appearance.arcadeDescription
        case .notteHolo: L10n.Appearance.notteHoloDescription
        case .foresta: L10n.Appearance.forestaDescription
        case .oceano: L10n.Appearance.oceanoDescription
        case .tramonto: L10n.Appearance.tramontoDescription
        }
    }

    /// Home navigation title in this theme's voice.
    var homeTitle: String {
        switch self {
        case .studio: L10n.Appearance.studioHome
        case .album: L10n.Appearance.albumHome
        case .arena: L10n.Appearance.arenaHome
        case .vetroProfondo: L10n.Appearance.vetroProfondoHome
        case .editoriale: L10n.Appearance.editorialeHome
        case .arcade: L10n.Appearance.arcadeHome
        case .notteHolo: L10n.Appearance.notteHoloHome
        case .foresta: L10n.Appearance.forestaHome
        case .oceano: L10n.Appearance.oceanoHome
        case .tramonto: L10n.Appearance.tramontoHome
        }
    }
}
