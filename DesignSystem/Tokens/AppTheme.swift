import Foundation
import Observation
import SwiftUI

/// A theme mode, not a different layout: structure stays identical across
/// themes, only palette values and corner radii change.
/// Studio = clean default, Album = softer collection variation (cold
/// neutrals, no cream/peach), Arena = high contrast for tournaments.
enum AppTheme: String, CaseIterable, Codable, Sendable {
    case studio
    case album
    case arena

    var name: String {
        rawValue.capitalized
    }

    /// Content card radius, always inside the 24-28 pt Studio pulito range.
    var cornerRadius: CGFloat {
        switch self {
        case .studio: 26
        case .album: 28
        case .arena: 24
        }
    }

    /// Trading-card radius inside grids, inside the 16-20 pt range.
    var gridCardRadius: CGFloat {
        switch self {
        case .studio: 18
        case .album: 20
        case .arena: 16
        }
    }

    var palette: PTLColors.ThemePalette {
        PTLColors.palette(for: self)
    }

    var systemImage: String {
        switch self {
        case .studio: "square.grid.2x2"
        case .album: "rectangle.stack"
        case .arena: "bolt.shield"
        }
    }

    var description: String {
        switch self {
        case .studio: L10n.Appearance.studioDescription
        case .album: L10n.Appearance.albumDescription
        case .arena: L10n.Appearance.arenaDescription
        }
    }
}

@Observable
@MainActor
final class AppAppearance {
    static let storageKey = "com.maurosabatino.poketrainerlab.interfaceStyle"
    private let preferences: UserDefaults
    var theme: AppTheme {
        didSet { preferences.set(theme.rawValue, forKey: Self.storageKey) }
    }

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
        theme = preferences.string(forKey: Self.storageKey).flatMap(AppTheme.init(rawValue:)) ?? .studio
    }
}

private struct AppThemeKey: EnvironmentKey {
    static let defaultValue: AppTheme = .studio
}

extension EnvironmentValues {
    var appTheme: AppTheme {
        get { self[AppThemeKey.self] }
        set { self[AppThemeKey.self] = newValue }
    }
}
