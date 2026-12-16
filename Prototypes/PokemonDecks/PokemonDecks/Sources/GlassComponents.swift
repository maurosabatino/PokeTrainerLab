import SwiftUI

enum ClayTheme {
    static let ink = Color(red: 0.08, green: 0.09, blue: 0.13)
    static let muted = Color(red: 0.31, green: 0.34, blue: 0.40)
    static let blush = Color(red: 0.82, green: 0.18, blue: 0.32)
    static let apricot = Color(red: 0.82, green: 0.44, blue: 0.09)
    static let mint = Color(red: 0.06, green: 0.51, blue: 0.38)
    static let sky = Color(red: 0.15, green: 0.43, blue: 0.86)
    static let lilac = Color(red: 0.43, green: 0.31, blue: 0.78)
    static let paper = Color(red: 0.98, green: 0.96, blue: 0.91)
    static let surface = Color(red: 1.00, green: 0.99, blue: 0.96)
    static let line = Color(red: 0.55, green: 0.48, blue: 0.40)
}

struct GlassPanel<Content: View>: View {
    let cornerRadius: CGFloat
    @ViewBuilder var content: Content

    init(cornerRadius: CGFloat = 26, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    var body: some View {
        content
            .padding(18)
            .clayGlass(cornerRadius: cornerRadius)
    }
}

struct RuleBadge: View {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.callout.weight(.semibold))
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.headline)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(ClayTheme.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .clayGlass(tint: tint.opacity(0.18), cornerRadius: 18, interactive: false)
    }
}

extension View {
    @ViewBuilder
    func liquidGlass(tint: Color = .clear, cornerRadius: CGFloat = 18, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.tint(tint).interactive(), in: .rect(cornerRadius: cornerRadius))
            } else {
                self.glassEffect(.regular.tint(tint), in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    @ViewBuilder
    func clayGlass(tint: Color = ClayTheme.paper.opacity(0.28), cornerRadius: CGFloat = 26, interactive: Bool = false) -> some View {
        self
            .liquidGlass(tint: tint, cornerRadius: cornerRadius, interactive: interactive)
            .background(ClayTheme.surface.opacity(0.18), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(.white.opacity(0.52), lineWidth: 1)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(ClayTheme.line.opacity(0.12), lineWidth: 0.7)
            }
            .shadow(color: ClayTheme.ink.opacity(0.10), radius: 22, x: 0, y: 12)
    }
}

struct ClayBlob: View {
    let color: Color
    let width: CGFloat
    let height: CGFloat
    let rotation: Angle

    var body: some View {
        UnevenRoundedRectangle(
            topLeadingRadius: width * 0.38,
            bottomLeadingRadius: width * 0.16,
            bottomTrailingRadius: width * 0.42,
            topTrailingRadius: width * 0.20,
            style: .continuous
        )
        .fill(color)
        .frame(width: width, height: height)
        .rotationEffect(rotation)
        .blur(radius: 18)
        .opacity(0.78)
    }
}

struct ClayPageBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    ClayTheme.paper,
                    ClayTheme.sky.opacity(0.11),
                    ClayTheme.apricot.opacity(0.10),
                    Color(.systemBackground)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            ClayBlob(color: ClayTheme.blush.opacity(0.18), width: 260, height: 190, rotation: .degrees(-18))
                .offset(x: -130, y: -300)
            ClayBlob(color: ClayTheme.mint.opacity(0.16), width: 230, height: 270, rotation: .degrees(22))
                .offset(x: 150, y: -120)
            ClayBlob(color: ClayTheme.lilac.opacity(0.15), width: 280, height: 210, rotation: .degrees(-10))
                .offset(x: 110, y: 300)
        }
        .ignoresSafeArea()
    }
}
