import SwiftUI
import PokeTrainerLabDomain

struct CardRulesView: View {
    let rules: [CardRuleBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "Testo carta")
                .font(.headline)

            if rules.isEmpty {
                Text(verbatim: "Nessun testo disponibile.")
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
