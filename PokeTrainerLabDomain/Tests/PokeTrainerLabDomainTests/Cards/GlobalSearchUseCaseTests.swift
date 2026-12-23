import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class GlobalSearchUseCaseTests {
    @Test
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
        #expect((results.decks.map(\.name)) == ["Dragapult ex"])
        #expect((results.species.map(\.dexID)) == [887])
        #expect((results.events.map(\.title)) == ["League Cup Dragapult meta"])
    }

    @Test
    func testShortQueryAndNoMatchAreEmpty() {
        let useCase = GlobalSearchUseCase()
        #expect(useCase.execute(.init(
            query: "d", decks: [Deck(name: "Dragapult")], species: [], events: []
        )).isEmpty)
        #expect(useCase.execute(.init(
            query: "zzzzz", decks: [Deck(name: "Dragapult")], species: [], events: []
        )).isEmpty)
    }

    @Test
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
        #expect((results.species.count) == 3)
    }

    @Test
    func testIndexPrefoldsNamesAndMatchesOneShotResults() {
        let decks = [Deck(name: "Pokémon League")]
        let species = [
            PokedexSpecies(
                dexID: 669, displayName: "Flabébé",
                searchableNames: ["Flabébé"], printings: []
            )
        ]
        let events = [PersonalEvent(title: "Città League Cup", startsAt: Date(), location: "Zürich")]
        let index = GlobalSearchUseCase.Index(decks: decks, species: species, events: events)
        let useCase = GlobalSearchUseCase()
        #expect((useCase.execute(index: index, query: "pokemon").decks.map(\.name)) == ["Pokémon League"])
        #expect((useCase.execute(index: index, query: "flabebe").species.map(\.dexID)) == [669])
        #expect((useCase.execute(index: index, query: "zurich").events.map(\.title)) == ["Città League Cup"])
        // The reused index and the one-shot convenience agree.
        #expect((useCase.execute(index: index, query: "league")) == (useCase.execute(.init(query: "league", decks: decks, species: species, events: events))))
    }
}
