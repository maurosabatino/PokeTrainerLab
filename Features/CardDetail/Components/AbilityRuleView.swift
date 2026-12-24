import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

struct AbilityRuleView: View {
    @Environment(\.appTheme) private var appTheme
    let ability: CardAbility

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Text(L10n.CardDetail.ability)
                .font(PTLTypography.captionSemibold)
                .foregroundStyle(appTheme.palette.accentText)
            Text(ability.name)
                .font(PTLTypography.headline)
                .foregroundStyle(appTheme.palette.textPrimary)
            if let text = ability.text, !text.isEmpty {
                Text(verbatim: CardRuleDisplayText.plainText(text))
                    .font(PTLTypography.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
