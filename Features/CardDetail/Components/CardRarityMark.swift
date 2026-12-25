import SwiftUI

/// Card-printing symbols retain their printed ink colors even on a dark
/// app theme. A tiny neutral backing keeps black ink legible.
struct CardRarityMark: View {
    let symbol: CardPrintingPresentation.RaritySymbol
    @ScaledMetric(relativeTo: .caption2) private var symbolSize = 9.5

    private var glyph: String {
        switch symbol {
        case .circle: "circle.fill"
        case .diamond: "diamond.fill"
        default: "star.fill"
        }
    }

    private var count: Int {
        switch symbol {
        case .doubleStar, .silverStars, .doubleGoldStar, .megaAttack: 2
        case .tripleGoldStar: 3
        default: 1
        }
    }

    private func ink(at index: Int) -> Color {
        switch symbol {
        case .silverStars: Color(red: 0.43, green: 0.47, blue: 0.51)
        case .goldStar, .doubleGoldStar, .tripleGoldStar: Color(red: 0.72, green: 0.45, blue: 0.05)
        case .aceSpecStar: Color(red: 0.89, green: 0.01, blue: 0.47)
        case .megaAttack: index == 0 ? Color(red: 0.88, green: 0.36, blue: 0.66) : Color(red: 0.18, green: 0.63, blue: 0.38)
        default: .black
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            if symbol == .megaHyper {
                megaHyperMark
            } else {
                ForEach(0..<count, id: \.self) { index in
                    Image(systemName: glyph)
                        .font(.system(size: symbolSize, weight: .medium))
                        .foregroundStyle(ink(at: index))
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(Color(red: 0.87, green: 0.90, blue: 0.92), in: RoundedRectangle(cornerRadius: 3))
        .accessibilityHidden(true)
    }
    /// Reconstructs the printed MHR shape as two nested four-point stars
    /// (not an unrelated five-point system glyph). The gold field and dark
    /// olive border match the MEG187 print and official checklist legend.
    private var megaHyperMark: some View {
        let outline = Color(red: 0.25, green: 0.30, blue: 0.04)
        return ZStack {
            MegaRarityStar()
                .fill(Color(red: 0.88, green: 0.79, blue: 0.27))
            MegaRarityStar()
                .strokeBorder(outline, lineWidth: 0.9)
            MegaRarityStar()
                .fill(outline)
                .scaleEffect(0.45)
        }
        .frame(width: symbolSize, height: symbolSize)
    }
}

/// Four symmetric points with concave diagonal valleys. The inset respects
/// the stroke width rather than clipping the four tips at tiny badge sizes.
private struct MegaRarityStar: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let points: [(CGFloat, CGFloat)] = [
            (0.5, 0), (0.65, 0.35), (1, 0.5), (0.65, 0.65),
            (0.5, 1), (0.35, 0.65), (0, 0.5), (0.35, 0.35)
        ]
        var path = Path()
        for (index, point) in points.enumerated() {
            let p = CGPoint(x: r.minX + point.0 * r.width, y: r.minY + point.1 * r.height)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}
