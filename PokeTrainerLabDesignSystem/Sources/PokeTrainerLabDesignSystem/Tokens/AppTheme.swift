import Foundation
import Observation
import SwiftUI

/// A theme mode, not a different layout: structure stays identical across
/// themes, only palette values and corner radii change. The catalog is
/// declarative — see `ThemeRegistry.swift` for every theme's complete
/// light/dark tokens and for how to add a new one. The raw value is the
/// persisted selection key, so existing values must never be renamed.
public enum AppTheme: String, CaseIterable, Codable, Sendable {
    case studio
    case album
    case arena
    case vetroProfondo = "vetro-profondo"
    case editoriale
    case arcade
    case notteHolo = "notte-holo"
    case foresta
    case oceano
    case tramonto

    /// Catalog fallback name; the app layer localizes it via
    /// `L10n.Appearance` (see `AppTheme+Description`).
    public var name: String {
        definition.fallbackName
    }

    /// Content card radius, always inside the 24-28 pt range.
    public var cornerRadius: CGFloat {
        definition.cornerRadius
    }

    /// Trading-card radius inside grids, inside the 16-20 pt range.
    public var gridCardRadius: CGFloat {
        definition.gridCardRadius
    }

    public var palette: PTLColors.ThemePalette {
        PTLColors.palette(for: self)
    }

    public var systemImage: String {
        definition.systemImage
    }
}

/// Persisted theme selection. Setting `theme` writes through to
/// `UserDefaults` immediately and, being `@Observable`, re-renders every
/// `AppThemeEnvironment` in the hierarchy in the same frame — the switch
/// is instant and app-wide, with no restart and no view rebuilding.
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

    /// Theme persisted by a previous launch, readable before the
    /// dependency container (and its `AppAppearance`) exists — e.g. for
    /// the launch skeleton background.
    public static func persistedTheme(preferences: UserDefaults = .standard) -> AppTheme {
        preferences.string(forKey: storageKey).flatMap(AppTheme.init(rawValue:)) ?? .studio
    }
}

/// Applies the selected theme to a subtree and keeps it live.
///
/// This wrapper is what makes the switch instant everywhere: it reads
/// `appearance.theme` in its own body, so `@Observable` tracking
/// re-renders it (and republishes `\.appTheme`, the tint and the
/// `AppAppearance` object itself) the moment the selection changes.
/// It must wrap not only the root content but also every sheet's
/// content: a sheet captures the environment values at presentation
/// time, so without a wrapper *inside* the sheet, changing the theme
/// from Settings (itself inside the Profile sheet) would leave the
/// sheet — and the gallery previewing the change — stuck on the old
/// theme until it was dismissed and reopened.
public struct AppThemeEnvironment<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let appearance: AppAppearance
    private let content: Content

    public init(appearance: AppAppearance, @ViewBuilder content: () -> Content) {
        self.appearance = appearance
        self.content = content()
    }

    public var body: some View {
        content
            .environment(\.appTheme, appearance.theme)
            .environment(appearance)
            .tint(appearance.theme.palette.accent)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 0.25),
                value: appearance.theme
            )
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
