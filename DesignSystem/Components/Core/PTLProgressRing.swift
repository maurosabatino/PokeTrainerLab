import SwiftUI

public struct PTLProgressRing: View {
    @Environment(\.appTheme) private var appTheme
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
                        Color(light: Color(red: 0.93, green: 0.94, blue: 0.95),
                              dark: Color(.systemGray6)),
                        lineWidth: 8
                    )

                // Foreground Ring
                Circle()
                    .trim(from: 0.0, to: CGFloat(min(progress, 1.0)))
                    .stroke(
                        PTLColors.accent(for: appTheme),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(Angle(degrees: -90))
                    .animation(.easeOut(duration: 0.8), value: progress)

                // Central Text
                VStack(spacing: 2) {
                    Text(progress, format: .percent.precision(.integerLength(0...0)))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(PTLColors.primaryText)

                    Text(title)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(PTLColors.secondaryText)
                }
            }
            .frame(width: 120, height: 120)

            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(PTLColors.secondaryText)
        }
    }
}

#Preview {
    PTLProgressRing(progress: 0.82, title: "Completato", subtitle: "725/884 Carte")
        .padding()
}
