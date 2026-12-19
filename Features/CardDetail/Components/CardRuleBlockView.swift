import SwiftUI
import PokeTrainerLabDomain

struct CardRuleBlockView: View {
    let rule: CardRuleBlock

    var body: some View {
        switch rule {
        case let .attack(attack):
            AttackRuleView(attack: attack)

        case let .ability(ability):
            AbilityRuleView(ability: ability)

        case let .textBox(textBox):
            TextBoxRuleView(
                title: textBox.name,
                subtitle: L10n.CardDetail.text,
                text: textBox.text,
                showRulePill: true
            )

        case let .reminder(textBox):
            TextBoxRuleView(
                title: textBox.name,
                subtitle: L10n.CardDetail.reminder,
                text: textBox.text
            )

        case let .unknown(textBox):
            TextBoxRuleView(
                title: textBox.name,
                subtitle: textBox.kind,
                text: textBox.text
            )
        }
    }
}
