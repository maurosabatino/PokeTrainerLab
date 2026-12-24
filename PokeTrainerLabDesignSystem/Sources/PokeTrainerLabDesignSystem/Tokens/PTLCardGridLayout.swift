import SwiftUI

/// Single source of truth for every card mosaic (slice I, 2026-12-20):
/// the artwork is the protagonist, so the grid spends almost no space
/// on chrome — minimal screen margin, tight gutters, no cell mat or
/// inner padding around the card image, and the essential info floats
/// as a discreet overlay on the artwork's bottom edge instead of
/// taking a text block (and cell height) underneath it.
///
/// Every mosaic call site reads these tokens instead of restating its
/// own spacing/padding/aspect numbers, so density changes land
/// everywhere at once — including screens owned by other slices
/// (PriceWatch, MyCollection), which inherit the tokens without their
/// files being edited here.
///
/// Normalized heights: a cell is exactly the artwork aspect ratio at
/// the column width. Info text reserves its lines inside the overlay
/// (`lineLimit(_:reservesSpace:)`), so overlay height is constant and
/// no cell can grow taller than its neighbours.
///
/// Performance: one shadow per cell. The artwork shadow is a single
/// tight pass (`ptlCardArtworkShadow`), the info overlay and the
/// discreet badges carry no shadow at all (hairline border + near-
/// opaque surface fill keep them legible over artwork), and mosaic
/// cells no longer stack a surface shadow under the artwork shadow.
public enum PTLCardGridLayout {
    /// Mosaic density chosen by the user: three columns.
    public static let columnCount = 3
    /// Horizontal gutter between artwork columns (was 12).
    public static let columnSpacing: CGFloat = 6
    /// Vertical gutter between artwork rows (was 12–16).
    public static let rowSpacing: CGFloat = 8
    /// Minimal horizontal margin between the mosaic and the screen
    /// edge in grid presentation (was 16). List presentation keeps
    /// the regular screen padding at its call sites.
    public static let screenInset: CGFloat = 8

    /// Trading-card artwork aspect ratio (width / height), shared by
    /// every mosaic cell and skeleton so heights stay normalized.
    public static let artworkAspectRatio: CGFloat = 0.716
    /// Corner radius matching the printed card's own corners.
    public static let artworkCornerRadius: CGFloat = PTLCornerRadius.sm

    /// Inset of floating badges (ownership, variants, selection)
    /// from the artwork edges.
    public static let badgeInset: CGFloat = 4
    /// Inset of the info overlay from the artwork edges.
    public static let infoOverlayInset: CGFloat = 4
    public static let infoOverlayHorizontalPadding: CGFloat = 6
    public static let infoOverlayVerticalPadding: CGFloat = 5
    public static let infoOverlayCornerRadius: CGFloat = 8
    /// Vertical rhythm inside the info overlay (name / metadata).
    public static let infoSpacing: CGFloat = 1
    /// Reserved overlay lines: the name wraps over two lines instead
    /// of truncating, metadata stays on one. Call sites reserve both
    /// so the overlay height never varies between cells.
    public static let nameLineLimit = 2
    public static let metadataLineLimit = 1

    /// Fixed sprite height in the Pokédex species mosaic, where the
    /// artwork is a sprite rather than a full card image.
    public static let speciesArtworkHeight: CGFloat = 72
    /// Fixed logo height in the collection set mosaic.
    public static let setLogoHeight: CGFloat = 52

    /// The shared three-column mosaic columns.
    public static var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: columnSpacing),
            count: columnCount
        )
    }
}

/// Discreet info overlay for mosaic cells: essential text (name in
/// `.caption` semibold, metadata in `.caption2`, both reserving their
/// lines) on a near-opaque surface strip floating over the artwork's
/// bottom edge. No shadow — the hairline border separates it from
/// the artwork without an offscreen pass per cell. Taps pass through
/// to the cell's navigation/selection handling.
public struct PTLCardGridInfoOverlay<Content: View>: View {
    @Environment(\.appTheme) private var appTheme
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PTLCardGridLayout.infoOverlayHorizontalPadding)
            .padding(.vertical, PTLCardGridLayout.infoOverlayVerticalPadding)
            .background(
                appTheme.palette.surface.opacity(0.92),
                in: RoundedRectangle(cornerRadius: PTLCardGridLayout.infoOverlayCornerRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: PTLCardGridLayout.infoOverlayCornerRadius)
                    .strokeBorder(appTheme.palette.border.opacity(0.55), lineWidth: 0.5)
            }
            .padding(PTLCardGridLayout.infoOverlayInset)
            .allowsHitTesting(false)
    }
}
