import Foundation
import XCTest
@testable import PokeTrainerLab

final class WidgetSnapshotTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_767_225_600)

    func testBuilderPicksEarliestFutureLeagueAndKeepsRecord() {
        let snapshot = WidgetSnapshotBuilder.build(
            WidgetSnapshotBuilder.Input(
                deckName: "Dragapult ex",
                wins: 13,
                losses: 8,
                ties: 1,
                leagueCandidates: [
                    WidgetLeagueCandidate(name: "Past Cup", date: now.addingTimeInterval(-86_400)),
                    WidgetLeagueCandidate(name: "Later Cup", date: now.addingTimeInterval(14 * 86_400)),
                    WidgetLeagueCandidate(name: "League Cup", date: now.addingTimeInterval(7 * 86_400))
                ],
                now: now
            )
        )
        XCTAssertEqual(snapshot.deckName, "Dragapult ex")
        XCTAssertEqual(snapshot.recordText, "13–8–1")
        XCTAssertEqual(snapshot.nextLeagueName, "League Cup")
    }

    func testBuilderNeverInventsDeckRecordOrLeague() {
        let snapshot = WidgetSnapshotBuilder.build(
            WidgetSnapshotBuilder.Input(
                deckName: "  ",
                wins: 0,
                losses: 0,
                ties: 0,
                leagueCandidates: [],
                now: now
            )
        )
        XCTAssertNil(snapshot.deckName)
        XCTAssertFalse(snapshot.hasRecord)
        XCTAssertNil(snapshot.recordText)
        XCTAssertNil(snapshot.nextLeagueName)
        XCTAssertNil(snapshot.nextLeagueDate)
    }

    func testStoreRoundTripsThroughInjectedDefaults() {
        let suite = "widget-snapshot-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)
        defer { defaults?.removePersistentDomain(forName: suite) }
        let store = WidgetSnapshotStore(defaults: defaults)
        let snapshot = WidgetSnapshot(
            deckName: "Gardevoir ex",
            wins: 2,
            losses: 1,
            ties: 0,
            nextLeagueName: nil,
            nextLeagueDate: nil,
            generatedAt: now
        )
        store.save(snapshot)
        XCTAssertEqual(store.load(), snapshot)
    }

    func testStoreWithoutDefaultsIsEmptyNotCrashing() {
        XCTAssertNil(WidgetSnapshotStore(defaults: nil).load())
    }

    func testTimelinePlannerClearsLeagueAtStartAndDropsStaleLeague() {
        let leagueDate = now.addingTimeInterval(7_200)
        let snapshot = WidgetSnapshot(
            deckName: nil, wins: nil, losses: nil, ties: nil,
            nextLeagueName: "League Cup", nextLeagueDate: leagueDate, generatedAt: now
        )
        XCTAssertTrue(snapshot.hasLeague)
        let plan = WidgetTimelinePlanner.plan(snapshot: snapshot, now: now)
        XCTAssertEqual(plan.entries.count, 2)
        XCTAssertEqual(plan.entries.last?.date, leagueDate)
        XCTAssertNil(plan.entries.last?.snapshot?.nextLeagueName)
        XCTAssertEqual(plan.refreshAfter, now.addingTimeInterval(3_600))

        let stale = WidgetTimelinePlanner.plan(
            snapshot: snapshot, now: leagueDate.addingTimeInterval(60)
        )
        XCTAssertEqual(stale.entries.count, 1)
        XCTAssertNil(stale.entries.first?.snapshot?.nextLeagueName)
    }

    func testBuilderClampsNegativeRecord() {
        let snapshot = WidgetSnapshotBuilder.build(.init(
            deckName: "Deck", wins: -1, losses: 0, ties: 0,
            leagueCandidates: [], now: now
        ))
        XCTAssertEqual(snapshot.wins, 0)
        XCTAssertFalse(snapshot.hasRecord)
    }
}
