import Foundation
import Observation
import SwiftUI

/// A visual composition, rather than just an accent color.
enum AppTheme: String, CaseIterable, Codable, Sendable {
    case studio
    case album
    case arena

    var name: String {
        rawValue.capitalized
    }

    var cornerRadius: CGFloat {
        self == .arena ? 16 : 26
    }

    var palette: PTLColors.ThemePalette {
        PTLColors.palette(for: self)
    }

    var systemImage: String {
        switch self {
        case .studio: "leaf"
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
