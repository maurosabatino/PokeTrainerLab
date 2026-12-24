import Foundation

/// Pure v1.1 deep-collection logic: placement arithmetic, pull/return
/// plans, ledger reconciliation, price snapshots/coverage, sweep
/// queue handling and bulk ownership deltas. No persistence here —
/// callers persist the returned values through
/// `DeepCollectionRepository` / `CardOwnershipRepository`.
public struct DeepCollectionUseCase: Sendable {
    public init() {}

    // MARK: Placements

    public func assignedCopies(placements: [CopyPlacement], variantID: String) -> Int {
        placements.filter { $0.variantID == variantID }.reduce(0) { $0 + $1.quantity }
    }

    /// Owned copies with no known place. Negative when placements
    /// claim more than ownership (ownership shrank elsewhere): the
    /// caller surfaces it and `trimmedToOwned` repairs it.
    public func unassignedCopies(
        placements: [CopyPlacement], variantID: String, ownedCopies: Int
    ) -> Int {
        ownedCopies - assignedCopies(placements: placements, variantID: variantID)
    }

    /// Merges duplicate (variant, location, position) rows and drops
    /// zero quantities. Position labels compare trimmed/case-folded
    /// so "Pagina 3" and "pagina 3 " are the same shelf.
    public func normalized(_ placements: [CopyPlacement]) -> [CopyPlacement] {
        var merged: [String: CopyPlacement] = [:]
        var order: [String] = []
        for placement in placements where placement.quantity > 0 {
            let label = placement.positionLabel.trimmingCharacters(in: .whitespaces)
            let key = "\(placement.variantID)|\(placement.locationID.uuidString)|\(label.lowercased())"
            if var existing = merged[key] {
                existing.quantity += placement.quantity
                existing.updatedAt = max(existing.updatedAt, placement.updatedAt)
                merged[key] = existing
            } else {
                var copy = placement
                copy.positionLabel = label
                merged[key] = copy
                order.append(key)
            }
        }
        return order.compactMap { merged[$0] }
    }

    /// Moves `quantity` unassigned copies of a printing into a place.
    public func assigning(
        placements: [CopyPlacement], variantID: String, ownedCopies: Int,
        locationID: UUID, positionLabel: String = "", quantity: Int, now: Date = Date()
    ) throws -> [CopyPlacement] {
        guard quantity > 0 else { throw DeepCollectionError.invalidQuantity(quantity) }
        let available = unassignedCopies(
            placements: placements, variantID: variantID, ownedCopies: ownedCopies
        )
        guard quantity <= available else {
            throw DeepCollectionError.insufficientCopies(
                variantID: variantID, requested: quantity, available: max(0, available)
            )
        }
        return normalized(placements + [CopyPlacement(
            variantID: variantID, locationID: locationID,
            positionLabel: positionLabel, quantity: quantity, updatedAt: now
        )])
    }

    /// Moves copies between places (split across binders, re-shelve).
    public func moving(
        placements: [CopyPlacement], placementID: UUID,
        toLocationID: UUID, positionLabel: String = "", quantity: Int, now: Date = Date()
    ) throws -> [CopyPlacement] {
        guard quantity > 0 else { throw DeepCollectionError.invalidQuantity(quantity) }
        guard let source = placements.first(where: { $0.id == placementID }) else {
            throw DeepCollectionError.insufficientCopies(
                variantID: "", requested: quantity, available: 0
            )
        }
        guard quantity <= source.quantity else {
            throw DeepCollectionError.insufficientCopies(
                variantID: source.variantID, requested: quantity, available: source.quantity
            )
        }
        var result = placements.map { placement -> CopyPlacement in
            guard placement.id == placementID else { return placement }
            var copy = placement
            copy.quantity -= quantity
            copy.updatedAt = now
            return copy
        }
        result.append(CopyPlacement(
            variantID: source.variantID, locationID: toLocationID,
            positionLabel: positionLabel, quantity: quantity, updatedAt: now
        ))
        return normalized(result)
    }

    /// Returns copies to the unassigned pool (place unknown again).
    public func unassigning(
        placements: [CopyPlacement], placementID: UUID, quantity: Int, now: Date = Date()
    ) throws -> [CopyPlacement] {
        guard quantity > 0 else { throw DeepCollectionError.invalidQuantity(quantity) }
        guard let source = placements.first(where: { $0.id == placementID }),
              quantity <= source.quantity else {
            throw DeepCollectionError.insufficientCopies(
                variantID: placements.first(where: { $0.id == placementID })?.variantID ?? "",
                requested: quantity,
                available: placements.first(where: { $0.id == placementID })?.quantity ?? 0
            )
        }
        return normalized(placements.map { placement in
            guard placement.id == placementID else { return placement }
            var copy = placement
            copy.quantity -= quantity
            copy.updatedAt = now
            return copy
        })
    }

    /// After ownership shrinks (stepper, bulk −1, sale) placements
    /// must not claim copies that no longer exist. Trims from the
    /// most recently touched placements first.
    public func trimmedToOwned(
        placements: [CopyPlacement], variantID: String, ownedCopies: Int, now: Date = Date()
    ) -> [CopyPlacement] {
        var excess = assignedCopies(placements: placements, variantID: variantID) - ownedCopies
        guard excess > 0 else { return normalized(placements) }
        let trimOrder = placements
            .filter { $0.variantID == variantID }
            .sorted { $0.updatedAt > $1.updatedAt }
            .map(\.id)
        var result = placements
        for id in trimOrder where excess > 0 {
            guard let index = result.firstIndex(where: { $0.id == id }) else { continue }
            let cut = min(excess, result[index].quantity)
            result[index].quantity -= cut
            result[index].updatedAt = now
            excess -= cut
        }
        return normalized(result)
    }

    // MARK: Binder summaries & filters

    public struct LocationSummary: Sendable, Hashable, Identifiable {
        public var id: UUID { location.id }
        public let location: StorageLocation
        public let copies: Int
        public let distinctPrintings: Int
        /// Copies / target, nil when no target is declared.
        public var targetFraction: Double? {
            guard let target = location.targetCopies, target > 0 else { return nil }
            return Double(copies) / Double(target)
        }
    }

    public func locationSummaries(
        locations: [StorageLocation], placements: [CopyPlacement]
    ) -> [LocationSummary] {
        locations.map { location in
            let own = placements.filter { $0.locationID == location.id }
            return LocationSummary(
                location: location,
                copies: own.reduce(0) { $0 + $1.quantity },
                distinctPrintings: Set(own.map(\.variantID)).count
            )
        }
    }

    /// Grid filter: kind, free text over name/physical place/note,
    /// archived only when explicitly requested. Stable sort order.
    public func filteredLocations(
        _ locations: [StorageLocation], kind: StorageLocationKind? = nil,
        query: String = "", includeArchived: Bool = false
    ) -> [StorageLocation] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        return locations
            .filter { includeArchived || !$0.isArchived }
            .filter { kind == nil || $0.kind == kind }
            .filter {
                needle.isEmpty
                    || $0.name.lowercased().contains(needle)
                    || $0.physicalPlace.lowercased().contains(needle)
                    || $0.note.lowercased().contains(needle)
            }
            .sorted {
                ($0.sortOrder, $0.name.lowercased())
                    < ($1.sortOrder, $1.name.lowercased())
            }
    }

    // MARK: Pull / return

    /// Allocates deck requirements to physical places: assigned
    /// copies first (grouped by location, so the user walks binder
    /// by binder), then unassigned, then declares the shortfall.
    /// The same groups read backwards are the return list.
    public func pullPlan(
        requirements: [PullRequirement], placements: [CopyPlacement],
        locations: [StorageLocation], ownerships: [CardOwnership]
    ) -> PullPlan {
        let ownedByVariant = Dictionary(
            ownerships.map { ($0.variantID, $0.copiesCount) },
            uniquingKeysWith: { first, _ in first }
        )
        let locationNames = Dictionary(
            locations.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first }
        )
        let locationOrder = Dictionary(
            locations.enumerated().map { ($0.element.id, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        var linesByLocation: [UUID?: [PullLine]] = [:]
        var missing: [PullRequirement] = []
        var totalNeeded = 0
        for requirement in requirements where requirement.quantity > 0 {
            totalNeeded += requirement.quantity
            var remaining = requirement.quantity
            let owned = ownedByVariant[requirement.variantID] ?? 0
            let ownPlacements = normalized(placements)
                .filter { $0.variantID == requirement.variantID }
                .sorted {
                    (locationOrder[$0.locationID] ?? Int.max, $0.positionLabel)
                        < (locationOrder[$1.locationID] ?? Int.max, $1.positionLabel)
                }
            var assignedAvailable = min(owned, ownPlacements.reduce(0) { $0 + $1.quantity })
            for placement in ownPlacements where remaining > 0 && assignedAvailable > 0 {
                let take = min(remaining, placement.quantity, assignedAvailable)
                guard take > 0 else { continue }
                linesByLocation[placement.locationID, default: []].append(PullLine(
                    variantID: requirement.variantID, displayName: requirement.displayName,
                    locationID: placement.locationID,
                    positionLabel: placement.positionLabel, quantity: take
                ))
                remaining -= take
                assignedAvailable -= take
            }
            if remaining > 0 {
                let unassigned = max(0, owned - ownPlacements.reduce(0) { $0 + $1.quantity })
                let take = min(remaining, unassigned)
                if take > 0 {
                    linesByLocation[nil, default: []].append(PullLine(
                        variantID: requirement.variantID, displayName: requirement.displayName,
                        locationID: nil, positionLabel: "", quantity: take
                    ))
                    remaining -= take
                }
            }
            if remaining > 0 {
                missing.append(PullRequirement(
                    variantID: requirement.variantID,
                    displayName: requirement.displayName, quantity: remaining
                ))
            }
        }
        let groups = linesByLocation
            .map { locationID, lines in
                PullGroup(
                    locationID: locationID,
                    locationName: locationID.flatMap { locationNames[$0] },
                    lines: lines.sorted {
                        ($0.displayName, $0.positionLabel) < ($1.displayName, $1.positionLabel)
                    }
                )
            }
            .sorted {
                let lhsOrder = $0.locationID.flatMap { locationOrder[$0] } ?? Int.max
                let rhsOrder = $1.locationID.flatMap { locationOrder[$0] } ?? Int.max
                return lhsOrder < rhsOrder
            }
        return PullPlan(groups: groups, missing: missing, totalNeeded: totalNeeded)
    }

    // MARK: Ledger

    public func ledgerNet(entries: [LedgerEntry], variantID: String) -> Int {
        entries.filter { $0.variantID == variantID }.reduce(0) { $0 + $1.signedQuantity }
    }

    /// Every printing that is owned or has ledger history, so both
    /// "owned but never recorded" and "recorded but gone" surface.
    public func reconciliations(
        ownerships: [CardOwnership], entries: [LedgerEntry]
    ) -> [LedgerReconciliation] {
        let owned = Dictionary(
            ownerships.map { ($0.variantID, $0.copiesCount) },
            uniquingKeysWith: { first, _ in first }
        )
        let variantIDs = Set(owned.keys).union(entries.map(\.variantID))
        return variantIDs.sorted().map { variantID in
            LedgerReconciliation(
                variantID: variantID,
                ownedCopies: owned[variantID] ?? 0,
                ledgerNetCopies: ledgerNet(entries: entries, variantID: variantID)
            )
        }
    }

    /// Correction that aligns the ledger to the owned quantity
    /// (opening balance for pre-ledger copies). Ownership itself is
    /// not touched: the shelf is the truth, the register catches up.
    public func openingCorrection(
        for reconciliation: LedgerReconciliation, now: Date = Date(), note: String = ""
    ) -> LedgerEntry? {
        guard reconciliation.discrepancy != 0 else { return nil }
        return LedgerEntry(
            variantID: reconciliation.variantID, kind: .correction,
            quantity: reconciliation.discrepancy,
            occurredAt: now, createdAt: now, note: note
        )
    }

    /// Reversal of a recorded movement, as a new correction entry.
    public func reversal(of entry: LedgerEntry, now: Date = Date()) -> LedgerEntry {
        LedgerEntry(
            variantID: entry.variantID, kind: .correction,
            quantity: -entry.signedQuantity,
            unitPrice: entry.unitPrice, currencyCode: entry.currencyCode,
            counterparty: entry.counterparty, source: entry.source,
            locationID: entry.locationID, positionLabel: entry.positionLabel,
            occurredAt: now, createdAt: now, batchID: entry.batchID,
            reversesEntryID: entry.id
        )
    }

    public struct LedgerApplication: Sendable, Hashable {
        public let ownedCopies: Int
        public let placements: [CopyPlacement]
    }

    /// Applies a movement to ownership + placements: inbound copies
    /// land in the entry's place (or unassigned), outbound copies
    /// leave from that place first, then anywhere, then unassigned.
    /// Selling more than owned throws instead of going negative.
    public func applying(
        entry: LedgerEntry, ownedCopies: Int, placements: [CopyPlacement], now: Date = Date()
    ) throws -> LedgerApplication {
        let delta = entry.signedQuantity
        guard delta != 0 else { throw DeepCollectionError.invalidQuantity(0) }
        let newOwned = ownedCopies + delta
        guard newOwned >= 0 else {
            throw DeepCollectionError.insufficientCopies(
                variantID: entry.variantID, requested: -delta, available: ownedCopies
            )
        }
        var result = placements
        if delta > 0, let locationID = entry.locationID {
            result.append(CopyPlacement(
                variantID: entry.variantID, locationID: locationID,
                positionLabel: entry.positionLabel, quantity: delta, updatedAt: now
            ))
        }
        if delta < 0 {
            result = trimmedToOwned(
                placements: result, variantID: entry.variantID,
                ownedCopies: newOwned, now: now
            )
        }
        return LedgerApplication(ownedCopies: newOwned, placements: normalized(result))
    }

    // MARK: Price history

    /// Snapshots from the stored TCGdex pricing the app already
    /// caches (Cardmarket trend, TCGplayer market price). Entries
    /// without a usable amount produce nothing — no invented prices.
    public func snapshots(
        from pricing: CardPricing, capturedAt: Date = Date()
    ) -> [PriceSnapshot] {
        pricing.entries.compactMap { entry in
            let amount: Double?
            let source: PriceSnapshotSource
            switch entry.market {
            case .cardmarket:
                amount = [entry.trend, entry.average, entry.low].compactMap(CardMarketPrintingProjection.positive).first
                source = .tcgdexCardmarket
            case .tcgPlayer:
                amount = [entry.marketPrice, entry.mid, entry.low].compactMap(CardMarketPrintingProjection.positive).first
                source = .tcgdexTCGplayer
            }
            guard let amount else { return nil }
            return PriceSnapshot(
                id: snapshotID(
                    variantID: pricing.variantID, source: source,
                    capturedAt: capturedAt, variantLabel: entry.variant,
                    currencyCode: entry.currencyCode, languageCode: pricing.language.identifier
                ),
                variantID: pricing.variantID, source: source,
                amount: amount, currencyCode: entry.currencyCode,
                capturedAt: capturedAt,
                sourceUpdatedAt: entry.updatedAt.flatMap(Self.parseISODate),
                languageCode: pricing.language.identifier,
                variantLabel: entry.variant
            )
        }
    }

    /// Snapshot from a CardTrader Zero quote (BYOK, user-enabled):
    /// the Zero minimum, with the fetch time and the language/
    /// condition the quote was filtered by.
    public func snapshot(
        from quote: CardTraderQuote, variantID: String
    ) -> PriceSnapshot? {
        guard let amount = quote.minimumZeroPriceEUR else { return nil }
        let condition: String? = switch quote.condition {
        case .any: nil
        case .nearMintOrBetter: "Near Mint+"
        case .mintOnly: "Mint"
        }
        return PriceSnapshot(
            id: snapshotID(
                variantID: variantID, source: .cardTraderZero,
                capturedAt: quote.fetchedAt, variantLabel: condition,
                currencyCode: "EUR", languageCode: quote.languageCode
            ),
            variantID: variantID, source: .cardTraderZero,
            amount: amount, currencyCode: "EUR",
            capturedAt: quote.fetchedAt,
            languageCode: quote.languageCode, condition: condition
        )
    }

    private func snapshotID(
        variantID: String, source: PriceSnapshotSource,
        capturedAt: Date, variantLabel: String?, currencyCode: String, languageCode: String?
    ) -> String {
        let day = Int(capturedAt.timeIntervalSince1970 / 86_400)
        return "\(variantID)|\(source.rawValue)|\(day)|\(variantLabel ?? "")|\(currencyCode)|\(languageCode ?? "")"
    }

    private static func parseISODate(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)
    }

    /// Latest snapshot per printing (any source), valued against
    /// owned copies, with coverage declared.
    public func coverage(
        ownerships: [CardOwnership], snapshots: [PriceSnapshot]
    ) -> PriceCoverage {
        var latestByVariant: [String: PriceSnapshot] = [:]
        for snapshot in snapshots where snapshot.amount.isFinite && snapshot.amount > 0 {
            if let current = latestByVariant[snapshot.variantID],
               current.capturedAt >= snapshot.capturedAt {
                continue
            }
            latestByVariant[snapshot.variantID] = snapshot
        }
        var totalCopies = 0
        var pricedCopies = 0
        var totals: [String: Double] = [:]
        var sources: Set<PriceSnapshotSource> = []
        var oldest: Date?
        var newest: Date?
        for ownership in ownerships where ownership.copiesCount > 0 {
            totalCopies += ownership.copiesCount
            guard let snapshot = latestByVariant[ownership.variantID] else { continue }
            pricedCopies += ownership.copiesCount
            totals[snapshot.currencyCode, default: 0]
                += snapshot.amount * Double(ownership.copiesCount)
            sources.insert(snapshot.source)
            oldest = min(oldest ?? snapshot.capturedAt, snapshot.capturedAt)
            newest = max(newest ?? snapshot.capturedAt, snapshot.capturedAt)
        }
        return PriceCoverage(
            totalCopies: totalCopies, pricedCopies: pricedCopies,
            totalsByCurrency: totals,
            sources: PriceSnapshotSource.allCases.filter { sources.contains($0) },
            oldestCapture: oldest, newestCapture: newest
        )
    }

    // MARK: Price series (homogeneous, no interpolation)

    public enum PriceHistoryRange: Int, Sendable, Hashable, CaseIterable {
        case days30 = 30
        case days90 = 90
        case days365 = 365
        case all = 0
    }

    /// Identity of one comparable series: same printing, source,
    /// currency, variant label, language and condition. Points from
    /// different series are never mixed into one line or one stat.
    public struct PriceSeriesStats: Sendable, Hashable, Identifiable {
        public var id: String {
            "\(variantID)|\(source.rawValue)|\(currencyCode)|\(variantLabel ?? "")"
                + "|\(languageCode ?? "")|\(condition ?? "")"
        }
        public let variantID: String
        public let source: PriceSnapshotSource
        public let currencyCode: String
        public let variantLabel: String?
        public let languageCode: String?
        public let condition: String?
        /// Actual observations only, oldest first. Gaps stay gaps:
        /// nothing is interpolated or carried forward.
        public let points: [PriceSnapshot]
        public var first: PriceSnapshot? { points.first }
        public var last: PriceSnapshot? { points.last }
        public var minimum: Double? { points.map(\.amount).min() }
        public var maximum: Double? { points.map(\.amount).max() }
        public var change: Double? {
            guard let first, let last, points.count > 1 else { return nil }
            return last.amount - first.amount
        }
        public var changePercent: Double? {
            guard let change, let first, first.amount > 0 else { return nil }
            return change / first.amount * 100
        }
    }

    public func priceSeries(
        snapshots: [PriceSnapshot], variantID: String? = nil,
        range: PriceHistoryRange = .all, now: Date = Date()
    ) -> [PriceSeriesStats] {
        let cutoff = range == .all
            ? Date.distantPast
            : now.addingTimeInterval(-Double(range.rawValue) * 86_400)
        let filtered = snapshots.filter {
            (variantID == nil || $0.variantID == variantID)
                && $0.capturedAt >= cutoff && $0.capturedAt <= now
                && $0.amount.isFinite && $0.amount > 0
        }
        let grouped = Dictionary(grouping: filtered) { snapshot in
            "\(snapshot.variantID)|\(snapshot.source.rawValue)"
                + "|\(snapshot.currencyCode)|\(snapshot.variantLabel ?? "")"
                + "|\(snapshot.languageCode ?? "")|\(snapshot.condition ?? "")"
        }
        return grouped.values.compactMap { points -> PriceSeriesStats? in
            let sorted = points.sorted { $0.capturedAt < $1.capturedAt }
            guard let head = sorted.first else { return nil }
            return PriceSeriesStats(
                variantID: head.variantID, source: head.source,
                currencyCode: head.currencyCode,
                variantLabel: head.variantLabel,
                languageCode: head.languageCode, condition: head.condition,
                points: sorted
            )
        }
        .sorted {
            ($0.variantID, $0.source.rawValue, $0.currencyCode)
                < ($1.variantID, $1.source.rawValue, $1.currencyCode)
        }
    }

    // MARK: Cost vs value

    public struct CostVsValue: Sendable, Hashable, Identifiable {
        public var id: String { currencyCode }
        public let currencyCode: String
        /// Priced inbound spend minus priced outbound proceeds.
        /// Unpriced movements are counted, never estimated.
        public let netCost: Double
        public let currentValue: Double
        public var delta: Double { currentValue - netCost }
        public let pricedLedgerEntries: Int
        public let totalLedgerEntries: Int
        public let pricedCopies: Int
        public let totalCopies: Int
        public var isComplete: Bool {
            pricedLedgerEntries == totalLedgerEntries
                && pricedCopies == totalCopies
        }
    }

    public func costVsValue(
        ledger: [LedgerEntry], ownerships: [CardOwnership],
        snapshots: [PriceSnapshot]
    ) -> [CostVsValue] {
        let coverage = coverage(ownerships: ownerships, snapshots: snapshots)
        var netByCurrency: [String: Double] = [:]
        var pricedByCurrency: [String: Int] = [:]
        var totalByCurrency: [String: Int] = [:]
        for entry in ledger where entry.kind != .correction {
            guard let currency = entry.currencyCode else { continue }
            totalByCurrency[currency, default: 0] += 1
            guard let total = entry.totalPrice else { continue }
            pricedByCurrency[currency, default: 0] += 1
            netByCurrency[currency, default: 0]
                += entry.kind.isInbound ? total : -total
        }
        let currencies = Set(netByCurrency.keys)
            .union(coverage.totalsByCurrency.keys)
        return currencies.sorted().map { currency in
            CostVsValue(
                currencyCode: currency,
                netCost: netByCurrency[currency] ?? 0,
                currentValue: coverage.totalsByCurrency[currency] ?? 0,
                pricedLedgerEntries: pricedByCurrency[currency] ?? 0,
                totalLedgerEntries: totalByCurrency[currency] ?? 0,
                pricedCopies: coverage.pricedCopies,
                totalCopies: coverage.totalCopies
            )
        }
    }

    // MARK: Sweep scan

    /// Enqueues a recognition. The same printing sighted again
    /// merges into its queue row (quantity and sightings grow, the
    /// duplicate is called out) instead of spawning a second row;
    /// a rejected row stays rejected and a fresh row starts.
    /// Next free pocket on the session's current page, given how
    /// many sightings already sit on that page. Returns the page to
    /// advance to when the page fills.
    public func nextPocket(
        session: SweepScanSession, pocketsPerPage: Int?
    ) -> (page: Int, pocket: Int?) {
        guard let pocketsPerPage, pocketsPerPage > 0 else {
            return (session.currentPage, nil)
        }
        let onPage = session.items
            .filter { $0.pageNumber == session.currentPage }
            .reduce(0) { $0 + $1.sightings }
            + session.appliedItems
            .filter { $0.pageNumber == session.currentPage }
            .reduce(0) { $0 + $1.sightings }
        if onPage >= pocketsPerPage {
            return (session.currentPage + 1, 1)
        }
        return (session.currentPage, onPage + 1)
    }

    public func enqueueing(
        session: SweepScanSession, item: SweepScanItem, now: Date = Date(),
        pocketsPerPage: Int? = nil
    ) -> SweepScanSession {
        var result = session
        var item = item
        if item.pageNumber == nil {
            let slot = nextPocket(session: result, pocketsPerPage: pocketsPerPage)
            item.pageNumber = slot.page
            item.pocketIndex = slot.pocket
            result.currentPage = slot.page
        }
        if let index = result.items.firstIndex(where: {
            $0.variantID == item.variantID && $0.status != .rejected
        }) {
            result.items[index].quantity += max(1, item.quantity)
            result.items[index].sightings += 1
            if result.items[index].status == .confirmed {
                result.items[index].status = .pending
            }
        } else {
            result.items.append(item)
        }
        result.updatedAt = now
        return result
    }

    public func settingSweepItem(
        session: SweepScanSession, itemID: UUID,
        status: SweepItemStatus? = nil, quantity: Int? = nil, now: Date = Date()
    ) -> SweepScanSession {
        var result = session
        guard let index = result.items.firstIndex(where: { $0.id == itemID }) else {
            return result
        }
        if let status { result.items[index].status = status }
        if let quantity { result.items[index].quantity = max(0, quantity) }
        result.updatedAt = now
        return result
    }

    /// Undo for the queue: takes back the most recent sighting
    /// (decrementing a merged duplicate, removing a single row).
    public func undoingLastSweepSighting(
        session: SweepScanSession, now: Date = Date()
    ) -> SweepScanSession {
        var result = session
        guard let last = result.items.last else { return result }
        if last.sightings > 1 {
            result.items[result.items.count - 1].sightings -= 1
            result.items[result.items.count - 1].quantity =
                max(0, last.quantity - 1)
        } else {
            result.items.removeLast()
        }
        result.updatedAt = now
        return result
    }

    public struct SweepApplyPlan: Sendable, Hashable {
        public let batchID: UUID
        /// Ownership increments per printing.
        public let ownershipDeltas: [String: Int]
        public let ledgerEntries: [LedgerEntry]
        public let placements: [CopyPlacement]
    }

    /// Deterministic UUID from a stable string (FNV-1a expanded):
    /// the same session + confirmed queue always yields the same
    /// batch/entry ids, so re-applying is a replay, not a duplicate.
    public func deterministicUUID(_ seed: String) -> UUID {
        var bytes: [UInt8] = []
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for round in 0..<2 {
            for byte in seed.utf8 {
                hash ^= UInt64(byte) &+ UInt64(round)
                hash = hash &* 0x0000_0100_0000_01b3
            }
            for shift in stride(from: 56, through: 0, by: -8) {
                bytes.append(UInt8((hash >> UInt64(shift)) & 0xff))
            }
        }
        bytes[6] = (bytes[6] & 0x0f) | 0x50
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5],
            bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    /// Batch identity for a session's confirmed queue. An already
    /// recorded batch id wins, so a retry after a partial failure
    /// finishes the same batch instead of starting a second one.
    public func sweepBatchID(session: SweepScanSession) -> UUID {
        if let applied = session.appliedBatchID { return applied }
        let signature = session.confirmedItems
            .map { "\($0.id.uuidString):\($0.quantity)" }
            .sorted()
            .joined(separator: ",")
        return deterministicUUID("sweep|\(session.id.uuidString)|\(signature)")
    }

    /// What applying the confirmed queue writes: ownership deltas,
    /// one ledger entry per printing (when a kind was chosen) and
    /// placements into the session's target place, at the page/
    /// pocket each sighting was assigned when known. Pure plan —
    /// ids and timestamps are deterministic for a given batch, so
    /// persisting it twice is idempotent.
    public func sweepApplyPlan(
        session: SweepScanSession, batchID: UUID? = nil, now: Date? = nil
    ) -> SweepApplyPlan {
        let batchID = batchID ?? sweepBatchID(session: session)
        let now = now ?? session.updatedAt
        var deltas: [String: Int] = [:]
        for item in session.confirmedItems {
            deltas[item.variantID, default: 0] += item.quantity
        }
        let entries: [LedgerEntry] = session.ledgerKind.map { kind in
            deltas.sorted { $0.key < $1.key }.map { variantID, quantity in
                LedgerEntry(
                    id: deterministicUUID(
                        "sweep-entry|\(batchID.uuidString)|\(variantID)"
                    ),
                    variantID: variantID, kind: kind, quantity: quantity,
                    locationID: session.locationID,
                    positionLabel: session.positionLabel,
                    occurredAt: now, createdAt: now, batchID: batchID
                )
            }
        } ?? []
        var placements: [CopyPlacement] = []
        if let locationID = session.locationID {
            for item in session.confirmedItems {
                let label: String
                if let page = item.pageNumber, let pocket = item.pocketIndex {
                    label = "pagina \(page) tasca \(pocket)"
                } else if let page = item.pageNumber {
                    label = "pagina \(page)"
                } else {
                    label = session.positionLabel
                }
                placements.append(CopyPlacement(
                    id: deterministicUUID(
                        "sweep-placement|\(batchID.uuidString)|\(item.id.uuidString)"
                    ),
                    variantID: item.variantID, locationID: locationID,
                    positionLabel: label, quantity: item.quantity,
                    updatedAt: now
                ))
            }
            placements = normalized(placements)
        }
        return SweepApplyPlan(
            batchID: batchID, ownershipDeltas: deltas,
            ledgerEntries: entries, placements: placements
        )
    }

    /// Session shape after an apply: confirmed rows move to
    /// `appliedItems`, pending/rejected rows are preserved in the
    /// still-active queue, baselines are recorded for idempotent
    /// retry/undo. Applying again with no new confirmed rows is a
    /// no-op (the caller guards on `confirmedItems.isEmpty`).
    public func sessionAfterSweepApply(
        session: SweepScanSession, batchID: UUID,
        ownershipBaseline: [String: Int],
        placementsBaseline: [CopyPlacement], now: Date = Date()
    ) -> SweepScanSession {
        var result = session
        result.appliedItems = session.confirmedItems
        result.items = session.items.filter { $0.status != .confirmed }
        result.appliedBatchID = batchID
        result.appliedOwnershipBaseline = ownershipBaseline
        result.appliedPlacementsBaseline = placementsBaseline
        result.status = result.items.contains { $0.status == .pending }
            ? .active : .completed
        result.updatedAt = now
        return result
    }

    /// Session shape after undoing the batch: applied rows return
    /// to the queue as confirmed, batch bookkeeping clears, any
    /// pending rows queued meanwhile stay untouched.
    public func sessionAfterSweepUndo(
        session: SweepScanSession, now: Date = Date()
    ) -> SweepScanSession {
        var result = session
        let restored = session.appliedItems.isEmpty
            ? session.items.filter { $0.status == .confirmed }
            : session.appliedItems
        let restoredIDs = Set(restored.map(\.id))
        result.items = session.items.filter { !restoredIDs.contains($0.id) }
            + restored
        result.appliedItems = []
        result.appliedBatchID = nil
        result.appliedOwnershipBaseline = nil
        result.appliedPlacementsBaseline = nil
        result.status = .active
        result.updatedAt = now
        return result
    }

    /// Undo of an applied batch: reversal entries for its ledger
    /// rows plus the ownership decrements that mirror the plan.
    public func sweepUndoPlan(
        batchEntries: [LedgerEntry],
        alreadyReversedEntryIDs: Set<UUID> = [],
        now: Date = Date()
    ) -> (reversals: [LedgerEntry], ownershipDeltas: [String: Int]) {
        let live = batchEntries.filter {
            $0.reversesEntryID == nil
                && !alreadyReversedEntryIDs.contains($0.id)
        }
        var deltas: [String: Int] = [:]
        for entry in live {
            deltas[entry.variantID, default: 0] -= entry.signedQuantity
        }
        return (live.map { entry in
            var reversal = reversal(of: entry, now: now)
            reversal = LedgerEntry(
                id: deterministicUUID("sweep-reversal|\(entry.id.uuidString)"),
                variantID: reversal.variantID, kind: reversal.kind,
                quantity: reversal.quantity,
                unitPrice: reversal.unitPrice,
                currencyCode: reversal.currencyCode,
                counterparty: reversal.counterparty, source: reversal.source,
                locationID: reversal.locationID,
                positionLabel: reversal.positionLabel,
                occurredAt: reversal.occurredAt, createdAt: reversal.createdAt,
                batchID: reversal.batchID,
                reversesEntryID: reversal.reversesEntryID
            )
            return reversal
        }, deltas)
    }

    // MARK: Bulk selection

    /// Foto-style bulk ±N over a selection: returns only the rows
    /// that actually change, clamped at zero.
    /// Which printing a bulk delta lands on for one slot: +1 goes
    /// to the representative printing, -1 removes from the printing
    /// actually owned (most copies first), never from a printing
    /// with zero copies while a sibling variant is owned.
    public func bulkTargetVariantID(
        slotVariantIDs: [String], representativeVariantID: String,
        ownerships: [CardOwnership], delta: Int
    ) -> String? {
        guard delta != 0 else { return nil }
        if delta > 0 { return representativeVariantID }
        let owned = Dictionary(
            ownerships.map { ($0.variantID, $0.copiesCount) },
            uniquingKeysWith: { first, _ in first }
        )
        return slotVariantIDs
            .filter { (owned[$0] ?? 0) > 0 }
            .sorted {
                (owned[$0] ?? 0, $0) > (owned[$1] ?? 0, $1)
            }
            .first
    }

    public func bulkOwnershipDelta(
        ownerships: [CardOwnership], variantIDs: Set<String>, delta: Int,
        language: CardLanguage = .appDefault,
        catalogLanguage: CardLanguage = .appDefault
    ) -> [CardOwnership] {
        let byVariant = Dictionary(
            ownerships.map { ($0.variantID, $0) }, uniquingKeysWith: { first, _ in first }
        )
        return variantIDs.sorted().compactMap { variantID in
            let existing = byVariant[variantID] ?? CardOwnership(variantID: variantID)
            let updated = existing.applying(
                delta: delta, language: language, catalogLanguage: catalogLanguage
            )
            guard updated.copiesCount != existing.copiesCount else { return nil }
            return updated
        }
    }
}
