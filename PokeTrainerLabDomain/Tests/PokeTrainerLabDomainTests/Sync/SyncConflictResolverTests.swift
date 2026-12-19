import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class SyncConflictResolverTests: XCTestCase {
    private let resolver = SyncConflictResolver()
    private let older = Date(timeIntervalSince1970: 1_700_000_000)
    private let newer = Date(timeIntervalSince1970: 1_700_100_000)

    private func envelope(
        kind: SyncRecordKind = .ownership,
        id: String = "sv10-001_it-IT",
        updatedAt: Date,
        deletedAt: Date? = nil,
        payload: String
    ) -> SyncRecordEnvelope {
        SyncRecordEnvelope(
            kind: kind,
            recordID: id,
            updatedAt: updatedAt,
            deletedAt: deletedAt,
            payload: Data(payload.utf8)
        )
    }

    func testNewerRecordWinsRegardlessOfSide() {
        let local = envelope(updatedAt: newer, payload: "3")
        let remote = envelope(updatedAt: older, payload: "9")
        XCTAssertEqual(resolver.winner(local: local, remote: remote), local)
        XCTAssertEqual(resolver.winner(local: remote, remote: local), local)
    }

    func testTombstoneWinsOnTimestampTie() {
        let live = envelope(updatedAt: newer, payload: "3")
        let deleted = envelope(updatedAt: newer, deletedAt: newer, payload: "")
        XCTAssertEqual(resolver.winner(local: live, remote: deleted), deleted)
        XCTAssertEqual(resolver.winner(local: deleted, remote: live), deleted)
    }

    func testFullTieConvergesDeterministically() {
        let first = envelope(updatedAt: newer, payload: "aaa")
        let second = envelope(updatedAt: newer, payload: "bbb")
        XCTAssertEqual(
            resolver.winner(local: first, remote: second),
            resolver.winner(local: second, remote: first)
        )
    }

    func testMergeUnionsAndSortsByRecordID() {
        let deck = envelope(kind: .deck, id: "deck-1", updatedAt: older, payload: "deck")
        let ownershipOld = envelope(updatedAt: older, payload: "1")
        let ownershipNew = envelope(updatedAt: newer, payload: "4")
        let merged = resolver.merge(local: [ownershipOld, deck], remote: [ownershipNew])
        XCTAssertEqual(merged.map(\.id), ["deck:deck-1", "ownership:sv10-001_it-IT"])
        XCTAssertEqual(merged.last, ownershipNew)
    }
    func testMergeWithDuplicatedIDsWithinOneSideConverges() {
        let old = envelope(updatedAt: older, payload: "1")
        let new = envelope(updatedAt: newer, payload: "2")
        XCTAssertEqual(resolver.merge(local: [old, new, old], remote: []), [new])
        XCTAssertEqual(resolver.merge(local: [], remote: [new, old]), [new])
    }

    func testMergeEmptySidesIsEmpty() {
        XCTAssertTrue(resolver.merge(local: [], remote: []).isEmpty)
    }
}
