import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct AttackRuleView: View {
    @Environment(\.appTheme) private var appTheme
    let attack: CardAttack

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            if !attack.cost.isEmpty {
                ViewThatFits(in: .horizontal) {
                    energyCost
                    ScrollView(.horizontal) { energyCost }
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.md) {
                Text(attack.name)
                    .font(PTLTypography.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let damage = damageText {
                    Text(damage)
                        .font(PTLTypography.headline)
                        .monospacedDigit()
                        .fixedSize()
                }
            }
            .foregroundStyle(appTheme.palette.textPrimary)

            if let text = attack.text, !text.isEmpty {
                Text(verbatim: CardRuleDisplayText.plainText(text))
                    .font(PTLTypography.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var energyCost: some View {
        HStack(spacing: PTLSpacing.xxs) {
            ForEach(Array(attack.cost.enumerated()), id: \.offset) { _, energy in
                EnergyCircle(type: energy, size: 20)
            }
        }
    }

    private var damageText: String? {
        if let rawValue = attack.damage?.rawValue {
            return rawValue
        }
        if let amount = attack.damage?.amount {
            return String(amount)
        }
        return nil
    }
}
