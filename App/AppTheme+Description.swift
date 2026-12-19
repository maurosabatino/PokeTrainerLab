import PokeTrainerLabDesignSystem

extension AppTheme {
    var description: String {
        switch self {
        case .studio: L10n.Appearance.studioDescription
        case .album: L10n.Appearance.albumDescription
        case .arena: L10n.Appearance.arenaDescription
        }
    }
}
