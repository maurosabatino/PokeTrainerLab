import SwiftUI
import PokeTrainerLabDomain

struct AbilityRuleView: View {
    let ability: CardAbility

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: "Abilità")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(ability.name)
                .font(.headline)

            if let text = ability.text, !text.isEmpty {
                Text(text)
                    .font(.body)
            }
        }
        .padding()
        .background(.purple.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
