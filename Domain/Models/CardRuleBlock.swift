import Foundation

enum CardRuleBlock: Hashable {
    case attack(CardAttack)
    case ability(CardAbility)
    case textBox(CardTextBox)
    case reminder(CardTextBox)
    case unknown(CardTextBox)
}
