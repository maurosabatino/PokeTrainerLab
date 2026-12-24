import Foundation
import SwiftUI

/// Declarative theme catalog: the single place a theme is defined.
///
/// Adding a theme is three small steps, no other code changes:
/// 1. add a case to `AppTheme` (its raw value is the persisted key),
/// 2. add one entry below with a complete light/dark `PaletteSpec`
///    (every text pair must clear WCAG AA — `PTLDesignTokenTests`
///    iterates `AppTheme.allCases`, so a new theme is verified for free),
/// 3. add its localized name/description in `L10n.Appearance`.
///
/// Structure never changes across themes: only palette values, corner
/// radii and the catalog icon/name differ. `accentSecondary` and
/// `shadowInk` are decorative (gradients, swatches, shadows) and never
/// carry text; `heroEnd` is the far stop of the hero gradient and is
/// AA-checked against `heroText`/`heroSecondary` like `hero`.
struct ThemeDefinition {
    let fallbackName: String
    let systemImage: String
    let cornerRadius: CGFloat
    let gridCardRadius: CGFloat
    let spec: PTLColors.PaletteSpec
}

extension AppTheme {
    var definition: ThemeDefinition {
        // The registry is total over `allCases`; the fallback only guards
        // against a future case added without its registry entry, and
        // `PTLDesignTokenTests` fails in that situation.
        Self.registry[self] ?? Self.studioDefinition
    }

    static let studioDefinition = ThemeDefinition(
        fallbackName: "Studio pulito", systemImage: "square.grid.2x2", cornerRadius: 26, gridCardRadius: 18,
        spec: PTLColors.PaletteSpec(
            background: .init(light: 0xF4F6F9, dark: 0x0E1626),
            surface: .init(light: 0xFFFFFF, dark: 0x18253D),
            surfaceMuted: .init(light: 0xE9EDF3, dark: 0x22314F),
            textPrimary: .init(light: 0x17233B, dark: 0xEEF3FA),
            textSecondary: .init(light: 0x55657D, dark: 0xAFC0D8),
            accent: .init(light: 0x486AB8, dark: 0x93B4EE),
            accentText: .init(light: 0x3D5FA6, dark: 0xA9C4F5),
            accentSoft: .init(light: 0xDCE6F7, dark: 0x243A63),
            onAccent: .init(light: 0xFFFFFF, dark: 0x0E1626),
            success: .init(light: 0x1E7A5A, dark: 0x7FE3BC),
            successText: .init(light: 0x17684D, dark: 0x7FE3BC),
            successSoft: .init(light: 0xC9F0DC, dark: 0x173D31),
            warning: .init(light: 0x8A5A00, dark: 0xF2C14E),
            warningSoft: .init(light: 0xFBEBC8, dark: 0x3D2F10),
            danger: .init(light: 0xB42318, dark: 0xFF9D8F),
            dangerSoft: .init(light: 0xFDE3E0, dark: 0x451F1C),
            border: .init(light: 0xD8DFEA, dark: 0x2E4062),
            hero: .init(light: 0xDCE6F7, dark: 0x1D3159),
            heroEnd: .init(light: 0xC9D9F2, dark: 0x16264A),
            heroText: .init(light: 0x17233B, dark: 0xEEF3FA),
            heroSecondary: .init(light: 0x46586F, dark: 0xC3D2E8),
            accentSecondary: .init(light: 0x7FA6D9, dark: 0x5B84C4),
            shadowInk: .init(light: 0x17233B, dark: 0x050A14)
        )
    )

    static let registry: [AppTheme: ThemeDefinition] = [
        // Studio pulito: Neutrale freddo e indaco: il tema di riferimento, pulito e luminoso.
        .studio: studioDefinition,
        // Album: Violetto da raccoglitore: carte protagoniste, superfici morbide.
        .album: ThemeDefinition(
            fallbackName: "Album", systemImage: "rectangle.stack", cornerRadius: 28, gridCardRadius: 20,
            spec: PTLColors.PaletteSpec(
                background: .init(light: 0xECE8F7, dark: 0x14101F),
                surface: .init(light: 0xFBFAFF, dark: 0x211A33),
                surfaceMuted: .init(light: 0xDED6F2, dark: 0x2E2447),
                textPrimary: .init(light: 0x241B3A, dark: 0xF2EEFA),
                textSecondary: .init(light: 0x554A73, dark: 0xC6BBDE),
                accent: .init(light: 0x6346B8, dark: 0xB9A3F2),
                accentText: .init(light: 0x51379E, dark: 0xCBB8F7),
                accentSoft: .init(light: 0xDDD2F7, dark: 0x372A5C),
                onAccent: .init(light: 0xFFFFFF, dark: 0x1B1230),
                success: .init(light: 0x1E7A5A, dark: 0x7FE3BC),
                successText: .init(light: 0x17684D, dark: 0x7FE3BC),
                successSoft: .init(light: 0xC9F0DC, dark: 0x173D31),
                warning: .init(light: 0x8A5A00, dark: 0xF2C14E),
                warningSoft: .init(light: 0xFBEBC8, dark: 0x3D2F10),
                danger: .init(light: 0xB42318, dark: 0xFF9D8F),
                dangerSoft: .init(light: 0xFDE3E0, dark: 0x451F1C),
                border: .init(light: 0xCFC4E8, dark: 0x453468),
                hero: .init(light: 0x4B348C, dark: 0x2A1E4D),
                heroEnd: .init(light: 0x3A2780, dark: 0x1E1538),
                heroText: .init(light: 0xFFFFFF, dark: 0xF2EEFA),
                heroSecondary: .init(light: 0xE6DFFA, dark: 0xD8CCF5),
                accentSecondary: .init(light: 0x9B7EDE, dark: 0x7E63C9),
                shadowInk: .init(light: 0x241B3A, dark: 0x070410)
            )
        ),
        // Arena: Contrasto alto e hero navy: pensato per il giorno di lega.
        .arena: ThemeDefinition(
            fallbackName: "Arena", systemImage: "bolt.shield", cornerRadius: 24, gridCardRadius: 16,
            spec: PTLColors.PaletteSpec(
                background: .init(light: 0xE8EDF5, dark: 0x070D1A),
                surface: .init(light: 0xFFFFFF, dark: 0x101C31),
                surfaceMuted: .init(light: 0xD6E0EE, dark: 0x1B2B47),
                textPrimary: .init(light: 0x0D1830, dark: 0xF7FAFF),
                textSecondary: .init(light: 0x3F5170, dark: 0xC2D0E4),
                accent: .init(light: 0x2450B8, dark: 0x9DBDFF),
                accentText: .init(light: 0x1E439E, dark: 0xB7CFFF),
                accentSoft: .init(light: 0xC9D9F8, dark: 0x22365E),
                onAccent: .init(light: 0xFFFFFF, dark: 0x0A1526),
                success: .init(light: 0x14634A, dark: 0x8FF0C6),
                successText: .init(light: 0x0F563F, dark: 0x8FF0C6),
                successSoft: .init(light: 0xBCE8D2, dark: 0x123A2C),
                warning: .init(light: 0x7A4D00, dark: 0xFFCE54),
                warningSoft: .init(light: 0xF7E3B8, dark: 0x3A2C08),
                danger: .init(light: 0xA61C12, dark: 0xFFAB9E),
                dangerSoft: .init(light: 0xFADBD7, dark: 0x471E19),
                border: .init(light: 0xB9C9E0, dark: 0x2A3F63),
                hero: .init(light: 0x12264D, dark: 0x12264D),
                heroEnd: .init(light: 0x0B1B38, dark: 0x0B1B38),
                heroText: .init(light: 0xFFFFFF, dark: 0xFFFFFF),
                heroSecondary: .init(light: 0xD6E2F5, dark: 0xD6E2F5),
                accentSecondary: .init(light: 0xE8B33C, dark: 0xE8B33C),
                shadowInk: .init(light: 0x0D1830, dark: 0x02060F)
            )
        ),
        // Vetro profondo: Verde acqua profondo, superfici vetrose e calme.
        .vetroProfondo: ThemeDefinition(
            fallbackName: "Vetro profondo", systemImage: "drop.circle", cornerRadius: 28, gridCardRadius: 20,
            spec: PTLColors.PaletteSpec(
                background: .init(light: 0xDDEEEB, dark: 0x06201F),
                surface: .init(light: 0xF4FBFA, dark: 0x0C2E2C),
                surfaceMuted: .init(light: 0xC4E0DB, dark: 0x143D3A),
                textPrimary: .init(light: 0x0E2A28, dark: 0xE6F4F1),
                textSecondary: .init(light: 0x3E5F5B, dark: 0xA9CCC6),
                accent: .init(light: 0x0E6E6B, dark: 0x6FD3C9),
                accentText: .init(light: 0x0A5A57, dark: 0x8FE0D6),
                accentSoft: .init(light: 0xBFE6E0, dark: 0x144743),
                onAccent: .init(light: 0xFFFFFF, dark: 0x04201E),
                success: .init(light: 0x17684D, dark: 0x7FE3BC),
                successText: .init(light: 0x12573F, dark: 0x7FE3BC),
                successSoft: .init(light: 0xC2EAD6, dark: 0x123D2E),
                warning: .init(light: 0x7A4D00, dark: 0xF2C14E),
                warningSoft: .init(light: 0xF3E3BC, dark: 0x3A2C08),
                danger: .init(light: 0xA61C12, dark: 0xFFAB9E),
                dangerSoft: .init(light: 0xFADBD7, dark: 0x451F1C),
                border: .init(light: 0xA9CCC6, dark: 0x1E524D),
                hero: .init(light: 0x0B3D3A, dark: 0x0A3330),
                heroEnd: .init(light: 0x062B29, dark: 0x051F1D),
                heroText: .init(light: 0xFFFFFF, dark: 0xEFFFFB),
                heroSecondary: .init(light: 0xCDEAE4, dark: 0xBFE6E0),
                accentSecondary: .init(light: 0x3FA7B8, dark: 0x2E8CA0),
                shadowInk: .init(light: 0x0E2A28, dark: 0x02100F)
            )
        ),
        // Editoriale: Salvia e carta: liste ariose, tono da rivista.
        .editoriale: ThemeDefinition(
            fallbackName: "Editoriale", systemImage: "newspaper", cornerRadius: 24, gridCardRadius: 16,
            spec: PTLColors.PaletteSpec(
                background: .init(light: 0xF0F2E7, dark: 0x161A12),
                surface: .init(light: 0xFDFEF9, dark: 0x21271B),
                surfaceMuted: .init(light: 0xE0E6D2, dark: 0x2E3624),
                textPrimary: .init(light: 0x22301F, dark: 0xEFF3E4),
                textSecondary: .init(light: 0x4E5D49, dark: 0xBCC8AC),
                accent: .init(light: 0x47683A, dark: 0xA9C98F),
                accentText: .init(light: 0x3A5730, dark: 0xBED6A6),
                accentSoft: .init(light: 0xDCE8CF, dark: 0x31452A),
                onAccent: .init(light: 0xFFFFFF, dark: 0x16200F),
                success: .init(light: 0x2E6B34, dark: 0x9FE3A8),
                successText: .init(light: 0x255A2B, dark: 0x9FE3A8),
                successSoft: .init(light: 0xD2EBCB, dark: 0x1E3D24),
                warning: .init(light: 0x7A4D00, dark: 0xF2C14E),
                warningSoft: .init(light: 0xF3E3BC, dark: 0x3A2C08),
                danger: .init(light: 0xA61C12, dark: 0xFFAB9E),
                dangerSoft: .init(light: 0xFADBD7, dark: 0x451F1C),
                border: .init(light: 0xC6D2B2, dark: 0x46543A),
                hero: .init(light: 0x33482A, dark: 0x26361E),
                heroEnd: .init(light: 0x26361E, dark: 0x1A2614),
                heroText: .init(light: 0xFFFFFF, dark: 0xF4F8EA),
                heroSecondary: .init(light: 0xDDE8CF, dark: 0xD2E2BE),
                accentSecondary: .init(light: 0xA98F5F, dark: 0xC9B183),
                shadowInk: .init(light: 0x22301F, dark: 0x070A05)
            )
        ),
        // Arcade: Magenta e ciano: energia da sala giochi, senza perdere leggibilità.
        .arcade: ThemeDefinition(
            fallbackName: "Arcade", systemImage: "gamecontroller.fill", cornerRadius: 24, gridCardRadius: 16,
            spec: PTLColors.PaletteSpec(
                background: .init(light: 0xF6EAF6, dark: 0x170A1E),
                surface: .init(light: 0xFFFBFF, dark: 0x261233),
                surfaceMuted: .init(light: 0xEFD3EE, dark: 0x371B4A),
                textPrimary: .init(light: 0x2A1030, dark: 0xFBEFFB),
                textSecondary: .init(light: 0x5E4466, dark: 0xD9BEE0),
                accent: .init(light: 0xB0126E, dark: 0xFF8AC6),
                accentText: .init(light: 0x940E5C, dark: 0xFFA8D4),
                accentSoft: .init(light: 0xF8D2E9, dark: 0x4A1740),
                onAccent: .init(light: 0xFFFFFF, dark: 0x2A0A1E),
                success: .init(light: 0x17684D, dark: 0x7FE3BC),
                successText: .init(light: 0x12573F, dark: 0x7FE3BC),
                successSoft: .init(light: 0xC2EAD6, dark: 0x123D2E),
                warning: .init(light: 0x7A4D00, dark: 0xFFCE54),
                warningSoft: .init(light: 0xF7E3B8, dark: 0x3A2C08),
                danger: .init(light: 0xA61C12, dark: 0xFFAB9E),
                dangerSoft: .init(light: 0xFADBD7, dark: 0x471E19),
                border: .init(light: 0xE3B8E0, dark: 0x55265E),
                hero: .init(light: 0x3D1454, dark: 0x2A0E3D),
                heroEnd: .init(light: 0x2A0E3D, dark: 0x1B0729),
                heroText: .init(light: 0xFFFFFF, dark: 0xFFF0FA),
                heroSecondary: .init(light: 0xF3D3F2, dark: 0xEFC7EE),
                accentSecondary: .init(light: 0x17B8C4, dark: 0x2ED3E0),
                shadowInk: .init(light: 0x2A1030, dark: 0x0A0410)
            )
        ),
        // Notte holo: Viola notturno con riflessi olografici ciano.
        .notteHolo: ThemeDefinition(
            fallbackName: "Notte holo", systemImage: "moon.stars.fill", cornerRadius: 28, gridCardRadius: 20,
            spec: PTLColors.PaletteSpec(
                background: .init(light: 0xE9E6FA, dark: 0x0B0716),
                surface: .init(light: 0xF8F6FF, dark: 0x1A1230),
                surfaceMuted: .init(light: 0xD8D0F5, dark: 0x271C47),
                textPrimary: .init(light: 0x1E1438, dark: 0xF0EBFF),
                textSecondary: .init(light: 0x51456E, dark: 0xC2B6E2),
                accent: .init(light: 0x6D28C9, dark: 0xC4A6FF),
                accentText: .init(light: 0x5B21A8, dark: 0xD3BEFF),
                accentSoft: .init(light: 0xE0D4FA, dark: 0x372463),
                onAccent: .init(light: 0xFFFFFF, dark: 0x1A0E33),
                success: .init(light: 0x17684D, dark: 0x7FE3BC),
                successText: .init(light: 0x12573F, dark: 0x7FE3BC),
                successSoft: .init(light: 0xC2EAD6, dark: 0x123D2E),
                warning: .init(light: 0x7A4D00, dark: 0xFFCE54),
                warningSoft: .init(light: 0xF7E3B8, dark: 0x3A2C08),
                danger: .init(light: 0xA61C12, dark: 0xFFAB9E),
                dangerSoft: .init(light: 0xFADBD7, dark: 0x451F1C),
                border: .init(light: 0xC4B8EA, dark: 0x42306E),
                hero: .init(light: 0x1E1038, dark: 0x170C2E),
                heroEnd: .init(light: 0x120A26, dark: 0x0D0619),
                heroText: .init(light: 0xFFFFFF, dark: 0xF5F0FF),
                heroSecondary: .init(light: 0xDCD0FA, dark: 0xD3C6F7),
                accentSecondary: .init(light: 0x2EC4D8, dark: 0x54D8EA),
                shadowInk: .init(light: 0x1E1438, dark: 0x030208)
            )
        ),
        // Foresta: Verdi bosco e accento dorato: naturale e riposante.
        .foresta: ThemeDefinition(
            fallbackName: "Foresta", systemImage: "leaf.fill", cornerRadius: 26, gridCardRadius: 18,
            spec: PTLColors.PaletteSpec(
                background: .init(light: 0xE7F1E2, dark: 0x0C1710),
                surface: .init(light: 0xFAFDF7, dark: 0x16241A),
                surfaceMuted: .init(light: 0xD2E4C8, dark: 0x203324),
                textPrimary: .init(light: 0x182A1A, dark: 0xEBF5E6),
                textSecondary: .init(light: 0x435C46, dark: 0xAEC6B0),
                accent: .init(light: 0x2E6B34, dark: 0x8FD69A),
                accentText: .init(light: 0x255A2B, dark: 0xA8E3B2),
                accentSoft: .init(light: 0xCBE8C8, dark: 0x1E4429),
                onAccent: .init(light: 0xFFFFFF, dark: 0x0B1F0E),
                success: .init(light: 0x2E6B34, dark: 0x9FE3A8),
                successText: .init(light: 0x255A2B, dark: 0x9FE3A8),
                successSoft: .init(light: 0xD2EBCB, dark: 0x1E3D24),
                warning: .init(light: 0x7A4D00, dark: 0xF2C14E),
                warningSoft: .init(light: 0xF3E3BC, dark: 0x3A2C08),
                danger: .init(light: 0xA61C12, dark: 0xFFAB9E),
                dangerSoft: .init(light: 0xFADBD7, dark: 0x451F1C),
                border: .init(light: 0xB4CFAC, dark: 0x33503A),
                hero: .init(light: 0x1E4423, dark: 0x16331A),
                heroEnd: .init(light: 0x14301A, dark: 0x0D2111),
                heroText: .init(light: 0xFFFFFF, dark: 0xF0F8EA),
                heroSecondary: .init(light: 0xD6EBCB, dark: 0xCBE4BE),
                accentSecondary: .init(light: 0xC99A3C, dark: 0xE0B45C),
                shadowInk: .init(light: 0x182A1A, dark: 0x040A05)
            )
        ),
        // Oceano: Blu profondo e schiuma chiara: fresco e arioso.
        .oceano: ThemeDefinition(
            fallbackName: "Oceano", systemImage: "water.waves", cornerRadius: 28, gridCardRadius: 20,
            spec: PTLColors.PaletteSpec(
                background: .init(light: 0xE2F0F8, dark: 0x061826),
                surface: .init(light: 0xF7FCFF, dark: 0x0D283E),
                surfaceMuted: .init(light: 0xC9E2F2, dark: 0x153852),
                textPrimary: .init(light: 0x0E2A3D, dark: 0xEAF5FC),
                textSecondary: .init(light: 0x3D5A6E, dark: 0xAACBDE),
                accent: .init(light: 0x0B6391, dark: 0x7CC7EE),
                accentText: .init(light: 0x095377, dark: 0x9AD4F5),
                accentSoft: .init(light: 0xC2E2F5, dark: 0x14425F),
                onAccent: .init(light: 0xFFFFFF, dark: 0x052033),
                success: .init(light: 0x17684D, dark: 0x7FE3BC),
                successText: .init(light: 0x12573F, dark: 0x7FE3BC),
                successSoft: .init(light: 0xC2EAD6, dark: 0x123D2E),
                warning: .init(light: 0x7A4D00, dark: 0xF2C14E),
                warningSoft: .init(light: 0xF3E3BC, dark: 0x3A2C08),
                danger: .init(light: 0xA61C12, dark: 0xFFAB9E),
                dangerSoft: .init(light: 0xFADBD7, dark: 0x451F1C),
                border: .init(light: 0xA9CCDE, dark: 0x21506E),
                hero: .init(light: 0x0A3A5C, dark: 0x0A3050),
                heroEnd: .init(light: 0x062840, dark: 0x051E33),
                heroText: .init(light: 0xFFFFFF, dark: 0xEFF9FF),
                heroSecondary: .init(light: 0xCDE8F7, dark: 0xBFE0F5),
                accentSecondary: .init(light: 0x2EB8A6, dark: 0x54D8C4),
                shadowInk: .init(light: 0x0E2A3D, dark: 0x020C14)
            )
        ),
        // Tramonto: Arancio bruciato e luce calda di fine giornata.
        .tramonto: ThemeDefinition(
            fallbackName: "Tramonto", systemImage: "sunset.fill", cornerRadius: 26, gridCardRadius: 18,
            spec: PTLColors.PaletteSpec(
                background: .init(light: 0xFCEEE0, dark: 0x1D110B),
                surface: .init(light: 0xFFFAF3, dark: 0x2C1A11),
                surfaceMuted: .init(light: 0xF6DCC4, dark: 0x3D2517),
                textPrimary: .init(light: 0x3A2015, dark: 0xFBEFE3),
                textSecondary: .init(light: 0x73503C, dark: 0xD8BBA6),
                accent: .init(light: 0xB04A12, dark: 0xF2A56B),
                accentText: .init(light: 0x96400E, dark: 0xF7BC8A),
                accentSoft: .init(light: 0xFADBC2, dark: 0x4F2A14),
                onAccent: .init(light: 0xFFFFFF, dark: 0x331806),
                success: .init(light: 0x2E6B34, dark: 0x9FE3A8),
                successText: .init(light: 0x255A2B, dark: 0x9FE3A8),
                successSoft: .init(light: 0xD2EBCB, dark: 0x1E3D24),
                warning: .init(light: 0x7A4D00, dark: 0xFFCE54),
                warningSoft: .init(light: 0xF7E3B8, dark: 0x3A2C08),
                danger: .init(light: 0xA61C12, dark: 0xFFAB9E),
                dangerSoft: .init(light: 0xFADBD7, dark: 0x471E19),
                border: .init(light: 0xEBC4A4, dark: 0x5E3A22),
                hero: .init(light: 0x7A2E12, dark: 0x5E240E),
                heroEnd: .init(light: 0x5E240E, dark: 0x421806),
                heroText: .init(light: 0xFFFFFF, dark: 0xFFF3E6),
                heroSecondary: .init(light: 0xFBE0C8, dark: 0xF7D3B0),
                accentSecondary: .init(light: 0xE88B3A, dark: 0xF2A56B),
                shadowInk: .init(light: 0x3A2015, dark: 0x0D0502)
            )
        ),
    ]
}
