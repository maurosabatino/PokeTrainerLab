import Foundation
import Observation
import SwiftUI

/// A theme mode, not a different layout: structure stays identical across
/// themes, only palette values and corner radii change.
/// Studio = clean default, Album = softer collection variation (cold
/// neutrals, no cream/peach), Arena = high contrast for tournaments.
public enum AppTheme: String, CaseIterable, Codable, Sendable {
    case studio
    case album
    case arena

    public var name: String {
        rawValue.capitalized
    }

    /// Content card radius, always inside the 24-28 pt Studio pulito range.
    public var cornerRadius: CGFloat {
        switch self {
        case .studio: 26
        case .album: 28
        case .arena: 24
        }
    }

    /// Trading-card radius inside grids, inside the 16-20 pt range.
    public var gridCardRadius: CGFloat {
        switch self {
        case .studio: 18
        case .album: 20
        case .arena: 16
        }
    }

    public var palette: PTLColors.ThemePalette {
        PTLColors.palette(for: self)
    }

    public var systemImage: String {
        switch self {
        case .studio: "square.grid.2x2"
        case .album: "rectangle.stack"
        case .arena: "bolt.shield"
        }
    }

}

@Observable
@MainActor
public final class AppAppearance {
    public static let storageKey = "com.maurosabatino.poketrainerlab.interfaceStyle"
    private let preferences: UserDefaults
    public var theme: AppTheme {
        didSet { preferences.set(theme.rawValue, forKey: Self.storageKey) }
    }

    public init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
        theme = preferences.string(forKey: Self.storageKey).flatMap(AppTheme.init(rawValue:)) ?? .studio
    }
}

private struct AppThemeKey: EnvironmentKey {
    public static let defaultValue: AppTheme = .studio
}

public extension EnvironmentValues {
    var appTheme: AppTheme {
        get { self[AppThemeKey.self] }
        set { self[AppThemeKey.self] = newValue }
    }
}
