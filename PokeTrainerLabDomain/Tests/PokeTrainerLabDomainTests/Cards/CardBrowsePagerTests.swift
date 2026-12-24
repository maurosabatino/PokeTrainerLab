import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class CardBrowsePagerTests {
    private func card(_ id: String, number: String, language: CardLanguage = .english,
                      functionalID: String = "same") -> CardSummary {
        CardSummary(card: TestCardFactory.make(.init(
            id: id, collectorNumberNumerator: number, functionalCardID: functionalID, language: language
        )))
    }

    @Test
    func testVisibleOrderGroupsInterleavedFinishesPreservesSelectedPrinting() {
        let pager = CardBrowsePager(cards: [card("one", number: "001"), card("two", number: "002"),
                                            card("one-reverse", number: "001"), card("three", number: "003")],
                                    selectedID: "one-reverse", language: .english)
        #expect((pager.entries.map(\.id)) == ["one-reverse", "two", "three"])
        #expect((pager.initialIndex) == 0)
        #expect((pager.adjacent(to: 0, delta: -1)) == nil)
        #expect((pager.adjacent(to: 0, delta: 1)) == 1)
        #expect((pager.adjacent(to: 2, delta: 1)) == nil)
    }

    @Test
    func testDifferentLanguageOrGameplayNeverMerge() {
        let pager = CardBrowsePager(cards: [card("shared", number: "001"),
                                            card("shared", number: "001", language: .japanese),
                                            card("different", number: "001", functionalID: "other")],
                                    selectedID: "shared", language: .japanese)
        #expect((pager.entries.count) == 3)
        #expect((pager.initialIndex) == 1)
    }

    @Test
    func testMissingOriginAndInvalidStepsDoNotSelectARandomCard() {
        let pager = CardBrowsePager(cards: [card("one", number: "001")], selectedID: "absent", language: .english)
        #expect((pager.initialIndex) == nil)
        #expect((pager.adjacent(to: -1, delta: 1)) == nil)
        #expect((pager.adjacent(to: 0, delta: Int.max)) == nil)
    }
}
