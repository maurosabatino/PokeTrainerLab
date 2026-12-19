import SwiftUI
import PokeTrainerLabDomain

struct CardRulesView: View {
    let rules: [CardRuleBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.CardDetail.cardText)
                .font(.headline)

            if rules.isEmpty {
                Text(L10n.CardDetail.noCardText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(rules.enumerated()), id: \.offset) { _, rule in
                    CardRuleBlockView(rule: rule)
                }
            }
        }
    }
}
