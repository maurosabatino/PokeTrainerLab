import XCTest
@testable import PokeTrainerLabDomain

final class DeepCollectionTests: XCTestCase {
    private let useCase = DeepCollectionUseCase()
    private let binderA = UUID()
    private let binderB = UUID()
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    // MARK: Placements

    func test_assignSplitAcrossLocationsAndUnassigned() throws {
        var placements = try useCase.assigning(
            placements: [], variantID: "v1", ownedCopies: 5,
            locationID: binderA, positionLabel: "pagina 3", quantity: 3, now: now
        )
        placements = try useCase.assigning(
            placements: placements, variantID: "v1", ownedCopies: 5,
            locationID: binderB, positionLabel: "slot 1", quantity: 1, now: now
        )
        XCTAssertEqual(useCase.assignedCopies(placements: placements, variantID: "v1"), 4)
        XCTAssertEqual(
            useCase.unassignedCopies(placements: placements, variantID: "v1", ownedCopies: 5), 1
        )
        XCTAssertThrowsError(try useCase.assigning(
            placements: placements, variantID: "v1", ownedCopies: 5,
            locationID: binderA, quantity: 2, now: now
        ))
    }

    func test_moveAndUnassignAndNormalizeLabels() throws {
        let placement = CopyPlacement(
            variantID: "v1", locationID: binderA,
            positionLabel: "Pagina 3", quantity: 4, updatedAt: now
        )
        var placements = try useCase.moving(
            placements: [placement], placementID: placement.id,
            toLocationID: binderB, positionLabel: "pagina 3 ", quantity: 1, now: now
        )
        XCTAssertEqual(placements.count, 2)
        placements = try useCase.unassigning(
            placements: placements, placementID: placement.id, quantity: 3, now: now
        )
        XCTAssertEqual(useCase.assignedCopies(placements: placements, variantID: "v1"), 1)
        let merged = useCase.normalized([
            CopyPlacement(variantID: "v1", locationID: binderA, positionLabel: "A", quantity: 1),
            CopyPlacement(variantID: "v1", locationID: binderA, positionLabel: "a ", quantity: 2)
        ])
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged.first?.quantity, 3)
    }

    func test_trimToOwnedAfterOwnershipShrinks() {
        let placements = [
            CopyPlacement(
                variantID: "v1", locationID: binderA, quantity: 3,
                updatedAt: now.addingTimeInterval(-100)
            ),
            CopyPlacement(variantID: "v1", locationID: binderB, quantity: 2, updatedAt: now)
        ]
        let trimmed = useCase.trimmedToOwned(
            placements: placements, variantID: "v1", ownedCopies: 4, now: now
        )
        XCTAssertEqual(useCase.assignedCopies(placements: trimmed, variantID: "v1"), 4)
        XCTAssertEqual(trimmed.first { $0.locationID == binderB }?.quantity, 1)
    }

    // MARK: Pull / return

    func test_pullPlanGroupsByLocationAndDeclaresMissing() {
        let locations = [
            StorageLocation(id: binderA, name: "Binder A"),
            StorageLocation(id: binderB, name: "Scatola")
        ]
        let placements = [
            CopyPlacement(
                variantID: "v1", locationID: binderB, positionLabel: "scomp. 2", quantity: 2
            ),
            CopyPlacement(
                variantID: "v1", locationID: binderA, positionLabel: "pagina 3", quantity: 1
            )
        ]
        let plan = useCase.pullPlan(
            requirements: [
                PullRequirement(variantID: "v1", displayName: "Carta", quantity: 4),
                PullRequirement(variantID: "v2", displayName: "Altra", quantity: 2)
            ],
            placements: placements, locations: locations,
            ownerships: [
                CardOwnership(variantID: "v1", copiesCount: 4),
                CardOwnership(variantID: "v2", copiesCount: 1)
            ]
        )
        XCTAssertEqual(plan.totalNeeded, 6)
        XCTAssertEqual(plan.totalAllocated, 5)
        XCTAssertEqual(plan.missing, [
            PullRequirement(variantID: "v2", displayName: "Altra", quantity: 1)
        ])
        // Binder A first (location order), unassigned last: the same
        // groups are the return list.
        XCTAssertEqual(plan.groups.first?.locationName, "Binder A")
        XCTAssertNil(plan.groups.last?.locationID)
        XCTAssertEqual(plan.groups.last?.totalCopies, 2)
    }

    // MARK: Ledger

    func test_ledgerSignsReconciliationAndOpeningCorrection() {
        let entries = [
            LedgerEntry(variantID: "v1", kind: .purchase, quantity: 4, unitPrice: 2.5),
            LedgerEntry(variantID: "v1", kind: .sale, quantity: 1),
            LedgerEntry(variantID: "v1", kind: .tradeOut, quantity: 1),
            LedgerEntry(variantID: "v1", kind: .giftIn, quantity: 1),
            LedgerEntry(variantID: "v1", kind: .correction, quantity: -1)
        ]
        XCTAssertEqual(useCase.ledgerNet(entries: entries, variantID: "v1"), 2)
        XCTAssertEqual(entries[0].totalPrice, 10)
        let reconciliations = useCase.reconciliations(
            ownerships: [CardOwnership(variantID: "v1", copiesCount: 5)], entries: entries
        )
        XCTAssertEqual(reconciliations.first?.discrepancy, 3)
        let correction = useCase.openingCorrection(for: reconciliations[0], now: now)
        XCTAssertEqual(correction?.signedQuantity, 3)
        let aligned = entries + [correction].compactMap { $0 }
        XCTAssertEqual(useCase.ledgerNet(entries: aligned, variantID: "v1"), 5)
    }

    func test_applyingLedgerEntryMovesOwnershipAndPlacements() throws {
        let purchase = LedgerEntry(
            variantID: "v1", kind: .purchase, quantity: 2, locationID: binderA,
            positionLabel: "pagina 1"
        )
        let bought = try useCase.applying(
            entry: purchase, ownedCopies: 1, placements: [], now: now
        )
        XCTAssertEqual(bought.ownedCopies, 3)
        XCTAssertEqual(bought.placements.first?.quantity, 2)

        let sale = LedgerEntry(variantID: "v1", kind: .sale, quantity: 2)
        let sold = try useCase.applying(
            entry: sale, ownedCopies: bought.ownedCopies,
            placements: bought.placements, now: now
        )
        XCTAssertEqual(sold.ownedCopies, 1)
        XCTAssertEqual(useCase.assignedCopies(placements: sold.placements, variantID: "v1"), 1)

        XCTAssertThrowsError(try useCase.applying(
            entry: LedgerEntry(variantID: "v1", kind: .sale, quantity: 9),
            ownedCopies: 1, placements: [], now: now
        ))
    }

    func test_appendOnlyRepositoryRejectsRewriteAcceptsReplay() async throws {
        let repository = InMemoryDeepCollectionRepository()
        let entry = LedgerEntry(variantID: "v1", kind: .purchase, quantity: 1)
        try await repository.appendLedger([entry])
        try await repository.appendLedger([entry])
        let rewritten = LedgerEntry(
            id: entry.id, variantID: "v1", kind: .purchase, quantity: 99
        )
        do {
            try await repository.appendLedger([rewritten])
            XCTFail("rewrite must throw")
        } catch let error as DeepCollectionError {
            XCTAssertEqual(error, .appendOnlyConflict(entryID: entry.id))
        }
        let stored = try await repository.ledgerEntries()
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored.first?.quantity, 1)
    }

    // MARK: Price history

    func test_snapshotsFromStoredPricingAndCoverage() {
        let pricing = CardPricing(
            variantID: "v1", language: .english, sourceProvider: .tcgDex,
            refreshedAt: "2026-12-19T10:00:00Z",
            entries: [
                CardPriceEntry(
                    market: .cardmarket, currencyCode: "EUR",
                    updatedAt: "2026-12-18T00:00:00Z", trend: 12.5
                ),
                CardPriceEntry(
                    market: .tcgPlayer, currencyCode: "USD", marketPrice: 15
                ),
                CardPriceEntry(market: .cardmarket, currencyCode: "EUR")
            ]
        )
        let snapshots = useCase.snapshots(from: pricing, capturedAt: now)
        XCTAssertEqual(snapshots.count, 2)
        XCTAssertEqual(snapshots.first?.source, .tcgdexCardmarket)
        XCTAssertNotNil(snapshots.first?.sourceUpdatedAt)
        // Same capture day re-captures to the same ids (idempotent).
        let again = useCase.snapshots(from: pricing, capturedAt: now.addingTimeInterval(3600))
        XCTAssertEqual(Set(snapshots.map(\.id)), Set(again.map(\.id)))

        let coverage = useCase.coverage(
            ownerships: [
                CardOwnership(variantID: "v1", copiesCount: 2),
                CardOwnership(variantID: "v2", copiesCount: 3)
            ],
            snapshots: snapshots
        )
        XCTAssertEqual(coverage.totalCopies, 5)
        XCTAssertEqual(coverage.pricedCopies, 2)
        XCTAssertEqual(coverage.unpricedCopies, 3)
        XCTAssertEqual(coverage.totalsByCurrency.count, 1)
    }

    func test_snapshotFromCardTraderQuote() {
        let quote = CardTraderQuote(
            blueprintID: 1, languageCode: "it", condition: .nearMintOrBetter,
            zeroOffers: [CardTraderOffer(
                blueprintID: 1, priceCents: 499, currencyCode: "EUR", quantity: 1,
                rawCondition: "Near Mint", rawLanguage: "it",
                sellerUsername: nil, isZeroEligible: true
            )],
            totalOfferCount: 1, zeroOfferCount: 1,
            fetchedAt: now, isFromDeviceCache: false
        )
        let snapshot = useCase.snapshot(from: quote, variantID: "v1")
        XCTAssertEqual(snapshot?.amount, 4.99)
        XCTAssertEqual(snapshot?.source, .cardTraderZero)
        XCTAssertEqual(snapshot?.languageCode, "it")
        XCTAssertEqual(snapshot?.condition, "Near Mint+")
    }

    // MARK: Sweep scan

    func test_sweepQueueDuplicatesConfirmUndoAndApplyPlan() {
        var session = SweepScanSession(
            locationID: binderA, positionLabel: "pagina 9", ledgerKind: .purchase
        )
        let item = SweepScanItem(variantID: "v1", displayName: "Carta")
        session = useCase.enqueueing(session: session, item: item, now: now)
        session = useCase.enqueueing(
            session: session,
            item: SweepScanItem(variantID: "v1", displayName: "Carta"), now: now
        )
        XCTAssertEqual(session.items.count, 1)
        XCTAssertEqual(session.items.first?.quantity, 2)
        XCTAssertEqual(session.items.first?.isDuplicate, true)

        session = useCase.undoingLastSweepSighting(session: session, now: now)
        XCTAssertEqual(session.items.first?.quantity, 1)
        XCTAssertEqual(session.items.first?.sightings, 1)

        session = useCase.enqueueing(
            session: session,
            item: SweepScanItem(variantID: "v2", displayName: "Altra"), now: now
        )
        for queued in session.items {
            session = useCase.settingSweepItem(
                session: session, itemID: queued.id, status: .confirmed, now: now
            )
        }
        let plan = useCase.sweepApplyPlan(session: session, now: now)
        XCTAssertEqual(plan.ownershipDeltas, ["v1": 1, "v2": 1])
        XCTAssertEqual(plan.ledgerEntries.count, 2)
        XCTAssertTrue(plan.ledgerEntries.allSatisfy { $0.batchID == plan.batchID })
        XCTAssertEqual(plan.placements.count, 2)

        let undo = useCase.sweepUndoPlan(batchEntries: plan.ledgerEntries, now: now)
        XCTAssertEqual(undo.ownershipDeltas, ["v1": -1, "v2": -1])
        XCTAssertEqual(undo.reversals.count, 2)
        XCTAssertTrue(undo.reversals.allSatisfy { $0.kind == .correction })
    }

    func test_sweepSessionCodableRoundTripForResume() throws {
        let session = SweepScanSession(
            locationID: binderA, ledgerKind: .productPull,
            items: [SweepScanItem(variantID: "v1", displayName: "Carta", sightings: 2)]
        )
        let data = try JSONEncoder().encode(session)
        let decoded = try JSONDecoder().decode(SweepScanSession.self, from: data)
        XCTAssertEqual(decoded, session)
    }

    // MARK: Bulk + backup merge

    func test_bulkOwnershipDeltaClampsAndSkipsUnchanged() {
        let changed = useCase.bulkOwnershipDelta(
            ownerships: [CardOwnership(variantID: "v1", copiesCount: 1)],
            variantIDs: ["v1", "v2"], delta: -1
        )
        XCTAssertEqual(changed, [CardOwnership(variantID: "v1", copiesCount: 0)])
        let added = useCase.bulkOwnershipDelta(
            ownerships: [], variantIDs: ["v2"], delta: 1
        )
        XCTAssertEqual(added.first?.copiesCount, 1)
    }

    func test_backupDecodesLegacyEmptyAndMergesLedgerUnion() throws {
        let legacy = try JSONDecoder().decode(
            DeepCollectionBackup.self, from: Data("{}".utf8)
        )
        XCTAssertTrue(legacy.ledger.isEmpty)

        let entry = LedgerEntry(variantID: "v1", kind: .purchase, quantity: 1)
        let local = DeepCollectionBackup(ledger: [entry])
        let incoming = DeepCollectionBackup(ledger: [
            entry,
            LedgerEntry(variantID: "v2", kind: .giftIn, quantity: 1)
        ])
        let merged = try DeepCollectionMerge.merged(local: local, incoming: incoming)
        XCTAssertEqual(merged.ledger.count, 2)

        let conflict = DeepCollectionBackup(ledger: [
            LedgerEntry(id: entry.id, variantID: "v1", kind: .sale, quantity: 1)
        ])
        XCTAssertThrowsError(
            try DeepCollectionMerge.merged(local: local, incoming: conflict)
        )
    }
}
