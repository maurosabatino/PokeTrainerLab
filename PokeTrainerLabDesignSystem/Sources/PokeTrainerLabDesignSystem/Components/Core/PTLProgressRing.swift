import SwiftUI

public struct PTLProgressRing: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public let progress: Double
    public let title: String
    public let subtitle: String

    public init(progress: Double, title: String, subtitle: String) {
        self.progress = progress
        self.title = title
        self.subtitle = subtitle
    }

    public var body: some View {
        VStack(spacing: 8) {
            ZStack {
                // Background Track
                Circle()
                    .stroke(
                        appTheme.palette.surfaceMuted,
                        lineWidth: 8
                    )

                // Foreground Ring
                Circle()
                    .trim(from: 0.0, to: CGFloat(min(progress, 1.0)))
                    .stroke(
                        appTheme.palette.accent,
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(Angle(degrees: -90))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.8), value: progress)

                // Central Text
                VStack(spacing: 2) {
                    Text(progress, format: .percent.precision(.integerLength(0...0)))
                        .font(PTLTypography.title)
                        .foregroundStyle(appTheme.palette.textPrimary)

                    Text(title)
                        .font(PTLTypography.captionSemibold)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            .frame(width: 120, height: 120)

            Text(subtitle)
                .font(PTLTypography.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    PTLProgressRing(progress: 0.82, title: "Completato", subtitle: "725/884 Carte")
        .padding()
}
