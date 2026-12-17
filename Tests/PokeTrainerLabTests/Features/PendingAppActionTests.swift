import Foundation
import XCTest
@testable import PokeTrainerLab

final class PendingAppActionTests: XCTestCase {
    func testStoreConsumesOnceAndDropsStaleActions() throws {
        let suite = "pending-action-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PendingAppActionStore(defaults: defaults)
        let now = Date(timeIntervalSince1970: 1_767_225_600)
        let action = PendingAppAction(
            kind: .recordMatch, deckName: "Dragapult",
            opponentArchetype: "Gardevoir ex", outcome: "win", createdAt: now
        )
        store.save(action)
        XCTAssertEqual(store.consume(now: now), action)
        XCTAssertNil(store.consume(now: now))

        store.save(action)
        XCTAssertNil(store.consume(now: now.addingTimeInterval(25 * 3_600)))
    }

    func testStoreWithoutDefaultsIsNilSafe() {
        let store = PendingAppActionStore(defaults: nil)
        store.save(PendingAppAction(
            kind: .openDeck, deckName: "Deck", opponentArchetype: nil,
            outcome: nil, createdAt: Date()
        ))
        XCTAssertNil(store.consume())
    }
}
