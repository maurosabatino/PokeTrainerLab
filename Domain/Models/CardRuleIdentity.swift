import Foundation

struct CardRuleIdentity: Hashable {
    let marks: Set<CardRuleMark>

    init(marks: Set<CardRuleMark> = []) {
        self.marks = marks
    }

    var isSpecialRuleCard: Bool {
        !marks.isEmpty
    }

    func contains(_ mark: CardRuleMark) -> Bool {
        marks.contains(mark)
    }
}
