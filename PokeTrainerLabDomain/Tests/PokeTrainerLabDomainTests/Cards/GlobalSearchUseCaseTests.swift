import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class GlobalSearchUseCaseTests: XCTestCase {
    func testSearchRanksDecksSpeciesAndEvents() {
        let decks = [Deck(name: "Dragapult ex"), Deck(name: "Gardevoir ex")]
        let species = [
            PokedexSpecies(
                dexID: 887, displayName: "Dragapult",
                searchableNames: ["Dragapult", "Dragapult ex"], printings: []
            ),
            PokedexSpecies(
                dexID: 282, displayName: "Gardevoir",
                searchableNames: ["Gardevoir"], printings: []
            )
        ]
        let events = [
            PersonalEvent(title: "League Cup Dragapult meta", startsAt: Date()),
            PersonalEvent(title: "Regional", startsAt: Date(), location: "Milano")
        ]
        let results = GlobalSearchUseCase().execute(.init(
            query: "dragapult", decks: decks, species: species, events: events
        ))
        XCTAssertEqual(results.decks.map(\.name), ["Dragapult ex"])
        XCTAssertEqual(results.species.map(\.dexID), [887])
        XCTAssertEqual(results.events.map(\.title), ["League Cup Dragapult meta"])
    }

    func testShortQueryAndNoMatchAreEmpty() {
        let useCase = GlobalSearchUseCase()
        XCTAssertTrue(useCase.execute(.init(
            query: "d", decks: [Deck(name: "Dragapult")], species: [], events: []
        )).isEmpty)
        XCTAssertTrue(useCase.execute(.init(
            query: "zzzzz", decks: [Deck(name: "Dragapult")], species: [], events: []
        )).isEmpty)
    }

    func testDexNumberFindsSpeciesAndLimitApplies() {
        let species = (1...8).map {
            PokedexSpecies(
                dexID: 250 + $0, displayName: "Species \($0)",
                searchableNames: ["Species \($0)"], printings: []
            )
        }
        let results = GlobalSearchUseCase().execute(.init(
            query: "25", decks: [], species: species, events: [], limitPerSection: 3
        ))
        XCTAssertEqual(results.species.count, 3)
    }
}
