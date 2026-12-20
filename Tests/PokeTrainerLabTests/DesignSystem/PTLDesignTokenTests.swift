import Foundation
import XCTest
@testable import PokeTrainerLabDesignSystem

/// Theme catalog guarantees: exact approved Studio pulito values, WCAG
/// AA contrast for every text-bearing pair in every catalog theme
/// (light and dark), a complete declarative registry, visibly distinct
/// palettes, and shape radii inside the documented ranges.
final class PTLDesignTokenTests: XCTestCase {
    func test_studioLightMatchesApprovedTokens() {
        let spec = PTLColors.spec(for: .studio)
        XCTAssertEqual(spec.background.light, 0xF4F6F9)
        XCTAssertEqual(spec.surface.light, 0xFFFFFF)
        XCTAssertEqual(spec.surfaceMuted.light, 0xE9EDF3)
        XCTAssertEqual(spec.textPrimary.light, 0x17233B)
        // textSecondary/accent darkened in the 2026-12-17 accessibility
        // audit so every text pair clears WCAG AA (see PTLColors).
        XCTAssertEqual(spec.textSecondary.light, 0x55657D)
        XCTAssertEqual(spec.accent.light, 0x486AB8)
        XCTAssertEqual(spec.accentSoft.light, 0xDCE6F7)
        XCTAssertEqual(spec.success.light, 0x1E7A5A)
        XCTAssertEqual(spec.successSoft.light, 0xC9F0DC)
    }

    func test_allThemesMeetAAContrastLightAndDark() {
        for theme in AppTheme.allCases {
            let spec = PTLColors.spec(for: theme)
            let pairs: [(PTLColors.ColorSpec, PTLColors.ColorSpec)] = [
                (spec.textPrimary, spec.background),
                (spec.textPrimary, spec.surface),
                (spec.textPrimary, spec.accentSoft),
                (spec.textSecondary, spec.background),
                (spec.textSecondary, spec.surface),
                (spec.textSecondary, spec.surfaceMuted),
                (spec.accentText, spec.accentSoft),
                (spec.accentText, spec.surface),
                (spec.onAccent, spec.accent),
                (spec.successText, spec.successSoft),
                (spec.warning, spec.warningSoft),
                (spec.danger, spec.dangerSoft),
                (spec.heroText, spec.hero),
                (spec.heroSecondary, spec.hero),
                (spec.heroText, spec.heroEnd),
                (spec.heroSecondary, spec.heroEnd),
                // Pairs the accessibility audit found in real call sites:
                // accent as text/tint on background, secondary text on
                // accentSoft chips, status text on surface/background.
                (spec.accent, spec.background),
                (spec.accent, spec.surface),
                (spec.textSecondary, spec.accentSoft),
                (spec.accentText, spec.background),
                (spec.successText, spec.surface),
                (spec.successText, spec.background),
                (spec.warning, spec.surface),
                (spec.warning, spec.background),
                (spec.danger, spec.surface),
                (spec.danger, spec.background)
            ]
            for (foreground, background) in pairs {
                XCTAssertGreaterThanOrEqual(
                    contrastRatio(foreground.light, background.light), 4.5,
                    "\(theme) light pair below AA"
                )
                XCTAssertGreaterThanOrEqual(
                    contrastRatio(foreground.dark, background.dark), 4.5,
                    "\(theme) dark pair below AA"
                )
            }
        }
    }

    func test_cornerRadiiStayInDocumentedRanges() {
        for theme in AppTheme.allCases {
            XCTAssertTrue((24 ... 28).contains(theme.cornerRadius), "\(theme) card radius")
            XCTAssertTrue((16 ... 20).contains(theme.gridCardRadius), "\(theme) grid radius")
        }
        XCTAssertEqual(PTLCornerRadius.tabBar, 32)
        XCTAssertEqual(PTLCornerRadius.tabBarMargin, 16)
        XCTAssertTrue((24 ... 28).contains(PTLCornerRadius.card))
        XCTAssertTrue((16 ... 20).contains(PTLCornerRadius.gridCard))
    }

    func test_catalogRegistryIsCompleteAndPalettesAreDistinct() {
        // Every case has a registry entry (a theme added without one
        // would silently fall back to Studio and fail here), and the
        // catalog is the full ten-theme set.
        XCTAssertEqual(Set(AppTheme.registry.keys), Set(AppTheme.allCases))
        XCTAssertEqual(AppTheme.allCases.count, 10)
        // No two themes share a palette, and the visible identity
        // tokens (background, accent, hero) are never all equal, so
        // switching theme is always perceptible.
        for (index, theme) in AppTheme.allCases.enumerated() {
            for other in AppTheme.allCases.dropFirst(index + 1) {
                let spec = PTLColors.spec(for: theme)
                let otherSpec = PTLColors.spec(for: other)
                XCTAssertNotEqual(spec, otherSpec, "\(theme) vs \(other)")
                XCTAssertFalse(
                    spec.background == otherSpec.background
                        && spec.accent == otherSpec.accent
                        && spec.hero == otherSpec.hero,
                    "\(theme) vs \(other) would look identical"
                )
            }
        }
        // Studio pulito and Album stay cold: blue channel dominates red
        // in light neutrals, so no cream/peach palette can creep into
        // the default or the collection theme. (Tramonto is the one
        // explicitly warm catalog entry.)
        for theme in [AppTheme.studio, .album] {
            let spec = PTLColors.spec(for: theme)
            for hex in [spec.background.light, spec.surfaceMuted.light, spec.accentSoft.light] {
                XCTAssertGreaterThan(hex & 0xFF, (hex >> 16) & 0xFF, "\(theme)")
            }
        }
    }

    func test_spacingScaleIsMonotonicAndMotionRespectsReduceMotion() {
        let scale = [
            PTLSpacing.xxs, PTLSpacing.xs, PTLSpacing.sm, PTLSpacing.md,
            PTLSpacing.lg, PTLSpacing.xl, PTLSpacing.xxl
        ]
        XCTAssertEqual(scale, scale.sorted())
        XCTAssertGreaterThan(PTLSpacing.section, PTLSpacing.lg)
        XCTAssertNil(PTLMotion.animation(PTLMotion.quick, reduceMotion: true))
        XCTAssertNotNil(PTLMotion.animation(PTLMotion.quick, reduceMotion: false))
    }

    private func contrastRatio(_ first: UInt32, _ second: UInt32) -> Double {
        let firstLuminance = relativeLuminance(first)
        let secondLuminance = relativeLuminance(second)
        let lighter = max(firstLuminance, secondLuminance)
        let darker = min(firstLuminance, secondLuminance)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private func relativeLuminance(_ hex: UInt32) -> Double {
        let channels = [16, 8, 0].map { shift -> Double in
            let value = Double((hex >> shift) & 0xFF) / 255
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }
}
