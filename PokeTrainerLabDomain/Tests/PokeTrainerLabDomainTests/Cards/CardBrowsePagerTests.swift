import XCTest
@testable import PokeTrainerLabDomain

final class CardBrowsePagerTests: XCTestCase {
    private func card(_ id: String, number: String, language: CardLanguage = .english,
                      functionalID: String = "same") -> CardSummary {
        CardSummary(card: TestCardFactory.make(.init(
            id: id, collectorNumberNumerator: number, functionalCardID: functionalID, language: language
        )))
    }

    func testVisibleOrderGroupsInterleavedFinishesPreservesSelectedPrinting() {
        let pager = CardBrowsePager(cards: [card("one", number: "001"), card("two", number: "002"),
                                            card("one-reverse", number: "001"), card("three", number: "003")],
                                    selectedID: "one-reverse", language: .english)
        XCTAssertEqual(pager.entries.map(\.id), ["one-reverse", "two", "three"])
        XCTAssertEqual(pager.initialIndex, 0)
        XCTAssertNil(pager.adjacent(to: 0, delta: -1))
        XCTAssertEqual(pager.adjacent(to: 0, delta: 1), 1)
        XCTAssertNil(pager.adjacent(to: 2, delta: 1))
    }

    func testDifferentLanguageOrGameplayNeverMerge() {
        let pager = CardBrowsePager(cards: [card("shared", number: "001"),
                                            card("shared", number: "001", language: .japanese),
                                            card("different", number: "001", functionalID: "other")],
                                    selectedID: "shared", language: .japanese)
        XCTAssertEqual(pager.entries.count, 3)
        XCTAssertEqual(pager.initialIndex, 1)
    }

    func testMissingOriginAndInvalidStepsDoNotSelectARandomCard() {
        let pager = CardBrowsePager(cards: [card("one", number: "001")], selectedID: "absent", language: .english)
        XCTAssertNil(pager.initialIndex)
        XCTAssertNil(pager.adjacent(to: -1, delta: 1))
        XCTAssertNil(pager.adjacent(to: 0, delta: Int.max))
    }
}
