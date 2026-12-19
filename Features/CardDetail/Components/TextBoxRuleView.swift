import SwiftUI
import PokeTrainerLabDesignSystem

struct TextBoxRuleView: View {
    let title: String?
    let subtitle: String
    let text: String?
    var showRulePill: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title, !title.isEmpty {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PTLColors.primaryText)

                    if showRulePill {
                        Text(L10n.CardDetail.rule)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(PTLColors.secondaryText)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(PTLColors.surfaceMuted)
                            .clipShape(Capsule())
                    }
                }
            } else if !showRulePill {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
            }

            if let text, !text.isEmpty {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(PTLColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, PTLSpacing.xs)
    }
}
