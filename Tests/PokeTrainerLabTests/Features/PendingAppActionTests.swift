import Foundation
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class PendingAppActionTests {
    @Test
    func testStoreConsumesOnceAndDropsStaleActions() throws {
        let suite = "pending-action-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PendingAppActionStore(defaults: defaults)
        let now = Date(timeIntervalSince1970: 1_767_225_600)
        let action = PendingAppAction(
            kind: .recordMatch, deckName: "Dragapult",
            opponentArchetype: "Gardevoir ex", outcome: "win", createdAt: now
        )
        store.save(action)
        #expect((store.consume(now: now)) == action)
        #expect((store.consume(now: now)) == nil)

        store.save(action)
        #expect((store.consume(now: now.addingTimeInterval(25 * 3_600))) == nil)
    }

    @Test
    func testStoreWithoutDefaultsIsNilSafe() {
        let store = PendingAppActionStore(defaults: nil)
        store.save(PendingAppAction(
            kind: .openDeck, deckName: "Deck", opponentArchetype: nil,
            outcome: nil, createdAt: Date()
        ))
        #expect((store.consume()) == nil)
    }
}
