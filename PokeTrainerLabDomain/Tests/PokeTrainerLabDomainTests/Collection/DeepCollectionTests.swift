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

    // MARK: v1.1 fixes

    func test_binderLegacyDecodeAndSummaryFilters() throws {
        let legacy = """
        {"id":"\(binderA.uuidString)","name":"Binder A","kind":"binder",
         "note":"","sortOrder":0,"updatedAt":0}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let decoded = try decoder.decode(
            StorageLocation.self, from: Data(legacy.utf8)
        )
        XCTAssertEqual(decoded.physicalPlace, "")
        XCTAssertNil(decoded.coverVariantID)
        XCTAssertNil(decoded.targetCopies)
        XCTAssertNil(decoded.pocketsPerPage)

        var binder = decoded
        binder.physicalPlace = "scaffale studio"
        binder.targetCopies = 4
        binder.pocketsPerPage = 9
        var archived = StorageLocation(name: "Vecchio", sortOrder: 1)
        archived.archivedAt = now
        let summaries = useCase.locationSummaries(
            locations: [binder, archived],
            placements: [CopyPlacement(
                variantID: "v1", locationID: binderA, quantity: 2
            )]
        )
        XCTAssertEqual(summaries.first?.copies, 2)
        XCTAssertEqual(summaries.first?.targetFraction, 0.5)
        XCTAssertEqual(
            useCase.filteredLocations([binder, archived], query: "scaffale")
                .map(\.id),
            [binderA]
        )
        XCTAssertEqual(
            useCase.filteredLocations([binder, archived]).count, 1
        )
        XCTAssertEqual(
            useCase.filteredLocations(
                [binder, archived], includeArchived: true
            ).count,
            2
        )
    }

    func test_priceSeriesHomogeneousRangesNoInterpolation() {
        func snapshot(
            _ id: String, _ source: PriceSnapshotSource,
            _ amount: Double, daysAgo: Double, currency: String = "EUR"
        ) -> PriceSnapshot {
            PriceSnapshot(
                id: id, variantID: "v1", source: source, amount: amount,
                currencyCode: currency,
                capturedAt: now.addingTimeInterval(-daysAgo * 86_400)
            )
        }
        let snapshots = [
            snapshot("a", .tcgdexCardmarket, 10, daysAgo: 100),
            snapshot("b", .tcgdexCardmarket, 12, daysAgo: 10),
            snapshot("c", .tcgdexCardmarket, 15, daysAgo: 1),
            snapshot("d", .cardTraderZero, 11, daysAgo: 1),
            snapshot("e", .tcgdexTCGplayer, 20, daysAgo: 1, currency: "USD")
        ]
        let series90 = useCase.priceSeries(
            snapshots: snapshots, variantID: "v1", range: .days90, now: now
        )
        XCTAssertEqual(series90.count, 3)
        let cardmarket = series90.first { $0.source == .tcgdexCardmarket }
        XCTAssertEqual(cardmarket?.points.map(\.amount), [12, 15])
        XCTAssertEqual(cardmarket?.change, 3)
        XCTAssertEqual(cardmarket?.minimum, 12)
        let series30 = useCase.priceSeries(
            snapshots: snapshots, variantID: "v1", range: .days30, now: now
        )
        XCTAssertEqual(
            series30.first { $0.source == .tcgdexCardmarket }?.points.count, 2
        )
        XCTAssertEqual(
            useCase.priceSeries(
                snapshots: snapshots, variantID: "v1", range: .all, now: now
            ).first { $0.source == .tcgdexCardmarket }?.points.count,
            3
        )
    }

    func test_costVsValueDeclaresPartialCoverage() {
        let ledger = [
            LedgerEntry(
                variantID: "v1", kind: .purchase, quantity: 2,
                unitPrice: 5, currencyCode: "EUR"
            ),
            LedgerEntry(
                variantID: "v1", kind: .sale, quantity: 1,
                unitPrice: 8, currencyCode: "EUR"
            ),
            LedgerEntry(variantID: "v2", kind: .giftIn, quantity: 1,
                        currencyCode: "EUR")
        ]
        let rows = useCase.costVsValue(
            ledger: ledger,
            ownerships: [CardOwnership(variantID: "v1", copiesCount: 1)],
            snapshots: [PriceSnapshot(
                id: "s", variantID: "v1", source: .tcgdexCardmarket,
                amount: 15, currencyCode: "EUR", capturedAt: now
            )]
        )
        XCTAssertEqual(rows.first?.netCost, 2)
        XCTAssertEqual(rows.first?.currentValue, 15)
        XCTAssertEqual(rows.first?.delta, 13)
        XCTAssertEqual(rows.first?.isComplete, false)
    }

    func test_sweepPocketConfidencePendingPreservedIdempotentPlan() {
        var session = SweepScanSession(
            locationID: binderA, ledgerKind: .purchase
        )
        for index in 0..<10 {
            session = useCase.enqueueing(
                session: session,
                item: SweepScanItem(
                    variantID: "v\(index)", displayName: "Carta \(index)",
                    confidenceRawValue: index == 0 ? 1 : 4
                ),
                now: now, pocketsPerPage: 9
            )
        }
        XCTAssertEqual(session.items.first?.pageNumber, 1)
        XCTAssertEqual(session.items.first?.pocketIndex, 1)
        XCTAssertEqual(session.items.first?.isLowConfidence, true)
        XCTAssertEqual(session.items.last?.pageNumber, 2)
        XCTAssertEqual(session.items.last?.pocketIndex, 1)
        XCTAssertEqual(session.currentPage, 2)

        let first = session.items[0]
        session = useCase.settingSweepItem(
            session: session, itemID: first.id, status: .confirmed, now: now
        )
        let planA = useCase.sweepApplyPlan(session: session)
        let planB = useCase.sweepApplyPlan(session: session)
        XCTAssertEqual(planA.batchID, planB.batchID)
        XCTAssertEqual(planA.ledgerEntries, planB.ledgerEntries)
        XCTAssertEqual(planA.placements, planB.placements)
        XCTAssertEqual(
            planA.placements.first?.positionLabel, "pagina 1 tasca 1"
        )

        let applied = useCase.sessionAfterSweepApply(
            session: session, batchID: planA.batchID,
            ownershipBaseline: ["v0": 0], placementsBaseline: [], now: now
        )
        XCTAssertEqual(applied.pendingCount, 9)
        XCTAssertEqual(applied.appliedItems.count, 1)
        XCTAssertEqual(applied.status, .active)
        let undone = useCase.sessionAfterSweepUndo(session: applied, now: now)
        XCTAssertEqual(undone.confirmedItems.count, 1)
        XCTAssertEqual(undone.pendingCount, 9)
        XCTAssertNil(undone.appliedBatchID)

        let undo = useCase.sweepUndoPlan(
            batchEntries: planA.ledgerEntries,
            alreadyReversedEntryIDs: Set(planA.ledgerEntries.map(\.id)),
            now: now
        )
        XCTAssertTrue(undo.reversals.isEmpty)
        XCTAssertTrue(undo.ownershipDeltas.isEmpty)
    }

    func test_sweepLegacyItemAndSessionDecode() throws {
        let legacy = """
        {"id":"\(UUID().uuidString)","createdAt":0,"updatedAt":0,
         "status":"active","positionLabel":"",
         "items":[{"id":"\(UUID().uuidString)","variantID":"v1",
         "displayName":"Carta","quantity":1,"status":"pending"}]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let session = try decoder.decode(
            SweepScanSession.self, from: Data(legacy.utf8)
        )
        XCTAssertEqual(session.items.first?.sightings, 1)
        XCTAssertNil(session.items.first?.confidenceRawValue)
        XCTAssertEqual(session.currentPage, 1)
        XCTAssertTrue(session.appliedItems.isEmpty)
    }

    func test_bulkRemovalTargetsOwnedVariant() {
        let ownerships = [
            CardOwnership(variantID: "regular", copiesCount: 0),
            CardOwnership(variantID: "reverse", copiesCount: 2)
        ]
        XCTAssertEqual(
            useCase.bulkTargetVariantID(
                slotVariantIDs: ["regular", "reverse"],
                representativeVariantID: "regular",
                ownerships: ownerships, delta: -1
            ),
            "reverse"
        )
        XCTAssertEqual(
            useCase.bulkTargetVariantID(
                slotVariantIDs: ["regular", "reverse"],
                representativeVariantID: "regular",
                ownerships: ownerships, delta: 1
            ),
            "regular"
        )
        XCTAssertNil(useCase.bulkTargetVariantID(
            slotVariantIDs: ["regular"],
            representativeVariantID: "regular",
            ownerships: [], delta: -1
        ))
    }

    func test_watchThresholdUpdatePreservesGuards() {
        var watch = PriceWatchItem(
            variantID: "v1", cardName: "Carta", setCode: "OBF",
            collectorNumber: "1", language: .appDefault,
            hasStoredPricingSource: true, thresholdEUR: 10,
            createdAt: now, lastNotifiedPriceEUR: 9
        )
        watch = watch.updatingThreshold(8)
        XCTAssertEqual(watch.thresholdEUR, 8)
        XCTAssertEqual(watch.createdAt, now)
        XCTAssertEqual(watch.lastNotifiedPriceEUR, 9)
    }
}
