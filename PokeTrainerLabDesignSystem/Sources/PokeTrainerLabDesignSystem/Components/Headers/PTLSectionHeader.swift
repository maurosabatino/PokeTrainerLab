import SwiftUI

public struct PTLSectionHeader: View {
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
                .foregroundStyle(PTLColors.primaryText)

            if let subtitle {
                Text(subtitle)
                    .font(PTLTypography.subheadline)
                    .foregroundStyle(PTLColors.secondaryText)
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
