import Foundation
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class WidgetSnapshotTests {
    private let now = Date(timeIntervalSince1970: 1_767_225_600)

    @Test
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
        #expect((snapshot.deckName) == "Dragapult ex")
        #expect((snapshot.recordText) == "13–8–1")
        #expect((snapshot.nextLeagueName) == "League Cup")
    }

    @Test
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
        #expect((snapshot.deckName) == nil)
        #expect(!(snapshot.hasRecord))
        #expect((snapshot.recordText) == nil)
        #expect((snapshot.nextLeagueName) == nil)
        #expect((snapshot.nextLeagueDate) == nil)
    }

    @Test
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
        #expect((store.load()) == snapshot)
    }

    @Test
    func testStoreWithoutDefaultsIsEmptyNotCrashing() {
        #expect((WidgetSnapshotStore(defaults: nil).load()) == nil)
    }

    @Test
    func testTimelinePlannerClearsLeagueAtStartAndDropsStaleLeague() {
        let leagueDate = now.addingTimeInterval(7_200)
        let snapshot = WidgetSnapshot(
            deckName: nil, wins: nil, losses: nil, ties: nil,
            nextLeagueName: "League Cup", nextLeagueDate: leagueDate, generatedAt: now
        )
        #expect(snapshot.hasLeague)
        let plan = WidgetTimelinePlanner.plan(snapshot: snapshot, now: now)
        #expect((plan.entries.count) == 2)
        #expect((plan.entries.last?.date) == leagueDate)
        #expect((plan.entries.last?.snapshot?.nextLeagueName) == nil)
        #expect((plan.refreshAfter) == (now.addingTimeInterval(3_600)))

        let stale = WidgetTimelinePlanner.plan(
            snapshot: snapshot, now: leagueDate.addingTimeInterval(60)
        )
        #expect((stale.entries.count) == 1)
        #expect((stale.entries.first?.snapshot?.nextLeagueName) == nil)
    }

    @Test
    func testBuilderClampsNegativeRecord() {
        let snapshot = WidgetSnapshotBuilder.build(.init(
            deckName: "Deck", wins: -1, losses: 0, ties: 0,
            leagueCandidates: [], now: now
        ))
        #expect((snapshot.wins) == 0)
        #expect(!(snapshot.hasRecord))
    }
}
