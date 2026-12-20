import SwiftUI

public struct PTLSectionHeader: View {
    @Environment(\.appTheme) private var appTheme
    public let title: String
    public let subtitle: String?

    public init(
        _ title: String,
        subtitle: String? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(title)
                .font(PTLTypography.headline)
                .foregroundStyle(appTheme.palette.textPrimary)

            if let subtitle {
                Text(subtitle)
                    .font(PTLTypography.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }
}

#Preview {
    PTLSectionHeader(
        "Filtri",
        subtitle: "Raffina carte, mosse e archetipi competitivi"
    )
    .padding()
}
