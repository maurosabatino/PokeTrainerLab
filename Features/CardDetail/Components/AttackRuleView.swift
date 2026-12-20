import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct AttackRuleView: View {
    @Environment(\.appTheme) private var appTheme
    let attack: CardAttack

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            HStack(spacing: PTLSpacing.xs) {
                if !attack.cost.isEmpty {
                    HStack(spacing: 2) {
                        ForEach(Array(attack.cost.prefix(5).enumerated()), id: \.offset) { _, energy in
                            EnergyCircle(type: energy, size: 20)
                        }
                    }
                }

                Text(attack.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)

                Spacer()

                if let damage = damageText {
                    Text(damage)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(appTheme.palette.textPrimary)
                }
            }

            if let text = attack.text, !text.isEmpty {
                Text(text)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, PTLSpacing.xs)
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
