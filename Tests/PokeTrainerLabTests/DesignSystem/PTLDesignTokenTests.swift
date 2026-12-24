import Foundation
import Testing
@testable import PokeTrainerLabDesignSystem

/// Theme catalog guarantees: exact approved Studio pulito values, WCAG
/// AA contrast for every text-bearing pair in every catalog theme
/// (light and dark), a complete declarative registry, visibly distinct
/// palettes, and shape radii inside the documented ranges.
@Suite(.serialized)
final class PTLDesignTokenTests {
    @Test
    func test_studioLightMatchesApprovedTokens() {
        let spec = PTLColors.spec(for: .studio)
        #expect((spec.background.light) == 0xF4F6F9)
        #expect((spec.surface.light) == 0xFFFFFF)
        #expect((spec.surfaceMuted.light) == 0xE9EDF3)
        #expect((spec.textPrimary.light) == 0x17233B)
        // textSecondary/accent darkened in the 2026-12-17 accessibility
        // audit so every text pair clears WCAG AA (see PTLColors).
        #expect((spec.textSecondary.light) == 0x55657D)
        #expect((spec.accent.light) == 0x486AB8)
        #expect((spec.accentSoft.light) == 0xDCE6F7)
        #expect((spec.success.light) == 0x1E7A5A)
        #expect((spec.successSoft.light) == 0xC9F0DC)
    }

    @Test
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
                #expect(contrastRatio(foreground.light, background.light) >= 4.5, Comment(rawValue: "\(theme) light pair below AA"))
                #expect(contrastRatio(foreground.dark, background.dark) >= 4.5, Comment(rawValue: "\(theme) dark pair below AA"))
            }
        }
    }

    @Test
    func test_cornerRadiiStayInDocumentedRanges() {
        for theme in AppTheme.allCases {
            #expect((24 ... 28).contains(theme.cornerRadius), Comment(rawValue: "\(theme) card radius"))
            #expect((16 ... 20).contains(theme.gridCardRadius), Comment(rawValue: "\(theme) grid radius"))
        }
        #expect((PTLCornerRadius.tabBar) == 32)
        #expect((PTLCornerRadius.tabBarMargin) == 16)
        #expect((24 ... 28).contains(PTLCornerRadius.card))
        #expect((16 ... 20).contains(PTLCornerRadius.gridCard))
    }

    @Test
    func test_catalogRegistryIsCompleteAndPalettesAreDistinct() {
        // Every case has a registry entry (a theme added without one
        // would silently fall back to Studio and fail here), and the
        // catalog is the full ten-theme set.
        #expect(Set(AppTheme.registry.keys) == Set(AppTheme.allCases))
        #expect((AppTheme.allCases.count) == 10)
        // No two themes share a palette, and the visible identity
        // tokens (background, accent, hero) are never all equal, so
        // switching theme is always perceptible.
        for (index, theme) in AppTheme.allCases.enumerated() {
            for other in AppTheme.allCases.dropFirst(index + 1) {
                let spec = PTLColors.spec(for: theme)
                let otherSpec = PTLColors.spec(for: other)
                #expect(spec != otherSpec, Comment(rawValue: "\(theme) vs \(other)"))
                #expect(!(spec.background == otherSpec.background
                        && spec.accent == otherSpec.accent
                        && spec.hero == otherSpec.hero), Comment(rawValue: "\(theme) vs \(other) would look identical"))
            }
        }
        // Studio pulito and Album stay cold: blue channel dominates red
        // in light neutrals, so no cream/peach palette can creep into
        // the default or the collection theme. (Tramonto is the one
        // explicitly warm catalog entry.)
        for theme in [AppTheme.studio, .album] {
            let spec = PTLColors.spec(for: theme)
            for hex in [spec.background.light, spec.surfaceMuted.light, spec.accentSoft.light] {
                #expect((hex & 0xFF) > ((hex >> 16) & 0xFF), Comment(rawValue: "\(theme)"))
            }
        }
    }

    @Test
    func test_spacingScaleIsMonotonicAndMotionRespectsReduceMotion() {
        let scale = [
            PTLSpacing.xxs, PTLSpacing.xs, PTLSpacing.sm, PTLSpacing.md,
            PTLSpacing.lg, PTLSpacing.xl, PTLSpacing.xxl
        ]
        #expect(scale == (scale.sorted()))
        #expect((PTLSpacing.section) > (PTLSpacing.lg))
        #expect((PTLMotion.animation(PTLMotion.quick, reduceMotion: true)) == nil)
        #expect((PTLMotion.animation(PTLMotion.quick, reduceMotion: false)) != nil)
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
