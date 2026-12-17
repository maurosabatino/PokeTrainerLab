import Foundation
import XCTest
@testable import PokeTrainerLab

/// Studio pulito token guarantees: exact approved Studio values, WCAG AA
/// contrast for every text-bearing pair in every theme (light and dark),
/// and shape radii inside the documented ranges.
final class PTLDesignTokenTests: XCTestCase {
    func test_studioLightMatchesApprovedTokens() {
        let spec = PTLColors.spec(for: .studio)
        XCTAssertEqual(spec.background.light, 0xF4F6F9)
        XCTAssertEqual(spec.surface.light, 0xFFFFFF)
        XCTAssertEqual(spec.surfaceMuted.light, 0xE9EDF3)
        XCTAssertEqual(spec.textPrimary.light, 0x17233B)
        XCTAssertEqual(spec.textSecondary.light, 0x5B6B82)
        XCTAssertEqual(spec.accent.light, 0x4C6FBF)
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
                (spec.heroSecondary, spec.hero)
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

    func test_themesAreModesWithDistinctPalettes() {
        XCTAssertNotEqual(PTLColors.spec(for: .studio), PTLColors.spec(for: .album))
        XCTAssertNotEqual(PTLColors.spec(for: .studio), PTLColors.spec(for: .arena))
        // Album stays cold: blue channel dominates red in light neutrals,
        // so no cream/peach palette can creep back in.
        let album = PTLColors.spec(for: .album)
        for hex in [album.background.light, album.surfaceMuted.light, album.accentSoft.light] {
            XCTAssertGreaterThan(hex & 0xFF, (hex >> 16) & 0xFF)
        }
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
