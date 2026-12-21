import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct TextBoxRuleView: View {
    @Environment(\.appTheme) private var appTheme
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
                        .foregroundStyle(appTheme.palette.textPrimary)

                    if showRulePill {
                        Text(L10n.CardDetail.rule)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(appTheme.palette.surfaceMuted)
                            .clipShape(Capsule())
                    }
                }
            } else if !showRulePill {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }

            if let text, !text.isEmpty {
                Text(verbatim: CardRuleDisplayText.plainText(text))
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, PTLSpacing.xs)
    }
}
