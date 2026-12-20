import Foundation

// MARK: - v1.1 Deep collection
//
// The collection as a physical inventory: where each copy lives
// (binder/box/deck box + optional position), how it got there
// (append-only ledger), what it was worth over time (dated price
// snapshots from the sources the app already uses) and batch capture
// (sweep-scan sessions). Ownership (`CardOwnership`) stays the single
// quantity of record; placements only *distribute* those copies, so a
// library written before v1.1 reads as "everything unassigned" and no
// migration of existing quantities is needed.

public enum StorageLocationKind: String, Sendable, Hashable, Codable, CaseIterable {
    case binder
    case box
    case deckBox
    case other
}

/// A user-defined physical storage place. Archiving (instead of
/// deleting) keeps ledger/placement history readable.
public struct StorageLocation: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public var name: String
    public var kind: StorageLocationKind
    public var note: String
    public var sortOrder: Int
    public var updatedAt: Date
    public var archivedAt: Date?
    /// Where the binder/box physically lives ("scaffale studio",
    /// "cassetto 2"). Empty = not recorded.
    public var physicalPlace: String
    /// Printing shown as the binder cover in the grid, when chosen.
    public var coverVariantID: String?
    /// Optional completion target in copies (ring denominator).
    /// Nil = no target, no ring is invented.
    public var targetCopies: Int?
    /// Pockets per binder page (9 for a classic 3x3 page), used to
    /// derive page/pocket during a sweep. Nil = not a paged binder.
    public var pocketsPerPage: Int?

    public var isArchived: Bool { archivedAt != nil }

    public init(
        id: UUID = UUID(), name: String, kind: StorageLocationKind = .binder,
        note: String = "", sortOrder: Int = 0, updatedAt: Date = Date(),
        archivedAt: Date? = nil, physicalPlace: String = "",
        coverVariantID: String? = nil, targetCopies: Int? = nil,
        pocketsPerPage: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.note = note
        self.sortOrder = sortOrder
        self.updatedAt = updatedAt
        self.archivedAt = archivedAt
        self.physicalPlace = physicalPlace
        self.coverVariantID = coverVariantID
        self.targetCopies = targetCopies.flatMap { $0 > 0 ? $0 : nil }
        self.pocketsPerPage = pocketsPerPage.flatMap { $0 > 0 ? $0 : nil }
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, kind, note, sortOrder, updatedAt, archivedAt
        case physicalPlace, coverVariantID, targetCopies, pocketsPerPage
    }

    /// Legacy decode: archives written before the binder fields
    /// existed (or with a partial shape) read with empty/nil
    /// defaults instead of failing the whole archive.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        kind = try container.decodeIfPresent(
            StorageLocationKind.self, forKey: .kind
        ) ?? .binder
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        sortOrder = try container.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
            ?? Date(timeIntervalSince1970: 0)
        archivedAt = try container.decodeIfPresent(Date.self, forKey: .archivedAt)
        physicalPlace = try container.decodeIfPresent(
            String.self, forKey: .physicalPlace
        ) ?? ""
        coverVariantID = try container.decodeIfPresent(
            String.self, forKey: .coverVariantID
        )
        let target = try container.decodeIfPresent(Int.self, forKey: .targetCopies)
        targetCopies = target.flatMap { $0 > 0 ? $0 : nil }
        let pockets = try container.decodeIfPresent(Int.self, forKey: .pocketsPerPage)
        pocketsPerPage = pockets.flatMap { $0 > 0 ? $0 : nil }
    }
}

/// Copies of one printing living in one place. `positionLabel` is the
/// optional inside-the-location address the user actually uses
/// ("pagina 3", "slot 5", "divisore acqua", "scomparto 2"); empty
/// means "somewhere in this location". Copies with no placement are
/// unassigned — derived, never stored — so placements can never make
/// the owned total grow.
public struct CopyPlacement: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let variantID: String
    public let locationID: UUID
    public var positionLabel: String
    public var quantity: Int
    public var updatedAt: Date

    public init(
        id: UUID = UUID(), variantID: String, locationID: UUID,
        positionLabel: String = "", quantity: Int, updatedAt: Date = Date()
    ) {
        self.id = id
        self.variantID = variantID
        self.locationID = locationID
        self.positionLabel = positionLabel
        self.quantity = max(0, quantity)
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, variantID, locationID, positionLabel, quantity, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        variantID = try container.decode(String.self, forKey: .variantID)
        locationID = try container.decode(UUID.self, forKey: .locationID)
        positionLabel = try container.decodeIfPresent(
            String.self, forKey: .positionLabel
        ) ?? ""
        quantity = max(0, try container.decode(Int.self, forKey: .quantity))
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
            ?? Date(timeIntervalSince1970: 0)
    }
}

// MARK: - Ledger

public enum LedgerEntryKind: String, Sendable, Hashable, Codable, CaseIterable {
    case purchase
    case sale
    case tradeIn
    case tradeOut
    case giftIn
    case giftOut
    case productPull
    case correction

    /// Sign applied to the (positive) quantity. Corrections carry an
    /// already-signed quantity, so their sign is 1.
    public var sign: Int {
        switch self {
        case .purchase, .tradeIn, .giftIn, .productPull, .correction: 1
        case .sale, .tradeOut, .giftOut: -1
        }
    }

    public var isInbound: Bool { sign > 0 && self != .correction }
}

/// One append-only movement. Entries are never edited or deleted:
/// a mistake is fixed by a new `.correction` entry (optionally
/// pointing at the entry it reverses), so the audit trail survives.
/// This is a personal register, not investment advice.
public struct LedgerEntry: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let variantID: String
    public let kind: LedgerEntryKind
    /// Positive magnitude for every kind except `.correction`, where
    /// it is the signed delta itself.
    public let quantity: Int
    public let unitPrice: Double?
    public let currencyCode: String?
    public let counterparty: String
    public let source: String
    public let locationID: UUID?
    public let positionLabel: String
    public let occurredAt: Date
    public let createdAt: Date
    public let note: String
    /// Sweep-scan batch this entry belongs to, when captured in bulk.
    public let batchID: UUID?
    /// Entry this correction reverses, when it is a reversal.
    public let reversesEntryID: UUID?

    public var signedQuantity: Int { kind.sign * quantity }
    public var totalPrice: Double? {
        unitPrice.map { $0 * Double(abs(quantity)) }
    }

    public init(
        id: UUID = UUID(), variantID: String, kind: LedgerEntryKind, quantity: Int,
        unitPrice: Double? = nil, currencyCode: String? = nil,
        counterparty: String = "", source: String = "",
        locationID: UUID? = nil, positionLabel: String = "",
        occurredAt: Date = Date(), createdAt: Date = Date(), note: String = "",
        batchID: UUID? = nil, reversesEntryID: UUID? = nil
    ) {
        self.id = id
        self.variantID = variantID
        self.kind = kind
        self.quantity = kind == .correction ? quantity : abs(quantity)
        self.unitPrice = unitPrice.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        self.currencyCode = currencyCode
        self.counterparty = counterparty
        self.source = source
        self.locationID = locationID
        self.positionLabel = positionLabel
        self.occurredAt = occurredAt
        self.createdAt = createdAt
        self.note = note
        self.batchID = batchID
        self.reversesEntryID = reversesEntryID
    }
}

/// Owned quantity vs ledger net for one printing. A non-zero
/// `discrepancy` is expected for copies owned before the ledger
/// existed; it is surfaced, never silently "fixed".
public struct LedgerReconciliation: Sendable, Hashable, Identifiable {
    public var id: String { variantID }
    public let variantID: String
    public let ownedCopies: Int
    public let ledgerNetCopies: Int
    public var discrepancy: Int { ownedCopies - ledgerNetCopies }
    public var isReconciled: Bool { discrepancy == 0 }

    public init(variantID: String, ownedCopies: Int, ledgerNetCopies: Int) {
        self.variantID = variantID
        self.ownedCopies = ownedCopies
        self.ledgerNetCopies = ledgerNetCopies
    }
}

// MARK: - Price history

/// Only sources the app already uses. No scraping, no invented
/// prices: a gap in history stays a gap.
public enum PriceSnapshotSource: String, Sendable, Hashable, Codable, CaseIterable {
    case tcgdexCardmarket
    case tcgdexTCGplayer
    case cardTraderZero
}

/// One dated price observation for one printing. `capturedAt` is when
/// this device stored it; `sourceUpdatedAt` is the upstream stamp
/// when the source provides one (CardTrader data may additionally be
/// cached upstream up to 24h — the UI must say so).
public struct PriceSnapshot: Sendable, Hashable, Identifiable, Codable {
    /// Deterministic (variant + source + capture day + variant label)
    /// so re-capturing the same stored price is idempotent.
    public let id: String
    public let variantID: String
    public let source: PriceSnapshotSource
    public let amount: Double
    public let currencyCode: String
    public let capturedAt: Date
    public let sourceUpdatedAt: Date?
    public let languageCode: String?
    public let condition: String?
    public let variantLabel: String?

    public init(
        id: String, variantID: String, source: PriceSnapshotSource,
        amount: Double, currencyCode: String, capturedAt: Date,
        sourceUpdatedAt: Date? = nil, languageCode: String? = nil,
        condition: String? = nil, variantLabel: String? = nil
    ) {
        self.id = id
        self.variantID = variantID
        self.source = source
        self.amount = amount
        self.currencyCode = currencyCode
        self.capturedAt = capturedAt
        self.sourceUpdatedAt = sourceUpdatedAt
        self.languageCode = languageCode
        self.condition = condition
        self.variantLabel = variantLabel
    }
}

/// Declared coverage of a collection valuation: how many owned
/// copies have a price, from which sources, as of when. Totals are
/// grouped by currency and never converted with an invented rate.
public struct PriceCoverage: Sendable, Hashable {
    public let totalCopies: Int
    public let pricedCopies: Int
    public var unpricedCopies: Int { totalCopies - pricedCopies }
    public let totalsByCurrency: [String: Double]
    public let sources: [PriceSnapshotSource]
    public let oldestCapture: Date?
    public let newestCapture: Date?

    public init(
        totalCopies: Int, pricedCopies: Int, totalsByCurrency: [String: Double],
        sources: [PriceSnapshotSource], oldestCapture: Date?, newestCapture: Date?
    ) {
        self.totalCopies = totalCopies
        self.pricedCopies = pricedCopies
        self.totalsByCurrency = totalsByCurrency
        self.sources = sources
        self.oldestCapture = oldestCapture
        self.newestCapture = newestCapture
    }
}

// MARK: - Sweep scan

public enum SweepItemStatus: String, Sendable, Hashable, Codable {
    case pending
    case confirmed
    case rejected
}

public struct SweepScanItem: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let variantID: String
    public let displayName: String
    public let setCode: String
    public let collectorNumber: String
    public var quantity: Int
    public var status: SweepItemStatus
    /// How many times this printing was sighted in the session.
    /// `> 1` is the duplicate call-out: quantity already includes
    /// every sighting, the user confirms it is really that many.
    public var sightings: Int
    public let rawText: String
    /// Recognition confidence raw value (`ScannedCardMatch.Confidence`)
    /// captured at enqueue time; nil for manual/legacy rows. Low
    /// confidence rows are badged and never auto-confirmed.
    public var confidenceRawValue: Int?
    /// 1-based binder page / pocket this sighting was assigned to
    /// during the sweep, when the target is a paged binder.
    public var pageNumber: Int?
    public var pocketIndex: Int?

    public var isLowConfidence: Bool {
        (confidenceRawValue ?? Int.max) <= 2
    }

    public var isDuplicate: Bool { sightings > 1 }

    public init(
        id: UUID = UUID(), variantID: String, displayName: String,
        setCode: String = "", collectorNumber: String = "",
        quantity: Int = 1, status: SweepItemStatus = .pending,
        sightings: Int = 1, rawText: String = "",
        confidenceRawValue: Int? = nil, pageNumber: Int? = nil,
        pocketIndex: Int? = nil
    ) {
        self.id = id
        self.variantID = variantID
        self.displayName = displayName
        self.setCode = setCode
        self.collectorNumber = collectorNumber
        self.quantity = max(0, quantity)
        self.status = status
        self.sightings = max(1, sightings)
        self.rawText = rawText
        self.confidenceRawValue = confidenceRawValue
        self.pageNumber = pageNumber.flatMap { $0 > 0 ? $0 : nil }
        self.pocketIndex = pocketIndex.flatMap { $0 > 0 ? $0 : nil }
    }

    private enum CodingKeys: String, CodingKey {
        case id, variantID, displayName, setCode, collectorNumber
        case quantity, status, sightings, rawText
        case confidenceRawValue, pageNumber, pocketIndex
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        variantID = try container.decode(String.self, forKey: .variantID)
        displayName = try container.decodeIfPresent(
            String.self, forKey: .displayName
        ) ?? variantID
        setCode = try container.decodeIfPresent(String.self, forKey: .setCode) ?? ""
        collectorNumber = try container.decodeIfPresent(
            String.self, forKey: .collectorNumber
        ) ?? ""
        quantity = max(
            0, try container.decodeIfPresent(Int.self, forKey: .quantity) ?? 1
        )
        status = try container.decodeIfPresent(
            SweepItemStatus.self, forKey: .status
        ) ?? .pending
        sightings = max(
            1, try container.decodeIfPresent(Int.self, forKey: .sightings) ?? 1
        )
        rawText = try container.decodeIfPresent(String.self, forKey: .rawText) ?? ""
        confidenceRawValue = try container.decodeIfPresent(
            Int.self, forKey: .confidenceRawValue
        )
        let page = try container.decodeIfPresent(Int.self, forKey: .pageNumber)
        pageNumber = page.flatMap { $0 > 0 ? $0 : nil }
        let pocket = try container.decodeIfPresent(Int.self, forKey: .pocketIndex)
        pocketIndex = pocket.flatMap { $0 > 0 ? $0 : nil }
    }
}

public enum SweepSessionStatus: String, Sendable, Hashable, Codable {
    case active
    /// Apply intent persisted (batch id + baselines) but the writes
    /// may not have landed: retrying finishes the same batch.
    case applying
    case completed
    case discarded
}

/// A continuous batch-scanning session. Persisted after every change
/// so an interrupted session resumes exactly where it stopped;
/// nothing reaches ownership/ledger until the user applies the
/// confirmed queue, and applying is undoable as one batch.
public struct SweepScanSession: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let createdAt: Date
    public var updatedAt: Date
    public var status: SweepSessionStatus
    public var locationID: UUID?
    public var positionLabel: String
    /// Optional ledger kind recorded for every applied item
    /// (purchase, product pull, gift in, …). Nil = inventory only.
    public var ledgerKind: LedgerEntryKind?
    public var items: [SweepScanItem]
    public var appliedBatchID: UUID?
    /// Confirmed rows moved out of `items` by an apply, kept so the
    /// batch can be undone and pending rows survive the apply.
    public var appliedItems: [SweepScanItem]
    /// Ownership counts before the applied batch, per printing:
    /// re-applying writes baseline + delta (absolute), so a retry
    /// after a partial failure cannot double-count.
    public var appliedOwnershipBaseline: [String: Int]?
    /// Placements of the affected printings before the batch, same
    /// absolute-rewrite contract as the ownership baseline.
    public var appliedPlacementsBaseline: [CopyPlacement]?
    /// Current binder page the sweep is filling (1-based).
    public var currentPage: Int

    public var confirmedItems: [SweepScanItem] {
        items.filter { $0.status == .confirmed && $0.quantity > 0 }
    }
    public var pendingCount: Int { items.filter { $0.status == .pending }.count }
    public var confirmedCopies: Int { confirmedItems.reduce(0) { $0 + $1.quantity } }

    public init(
        id: UUID = UUID(), createdAt: Date = Date(), updatedAt: Date = Date(),
        status: SweepSessionStatus = .active, locationID: UUID? = nil,
        positionLabel: String = "", ledgerKind: LedgerEntryKind? = nil,
        items: [SweepScanItem] = [], appliedBatchID: UUID? = nil,
        appliedItems: [SweepScanItem] = [],
        appliedOwnershipBaseline: [String: Int]? = nil,
        appliedPlacementsBaseline: [CopyPlacement]? = nil,
        currentPage: Int = 1
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.status = status
        self.locationID = locationID
        self.positionLabel = positionLabel
        self.ledgerKind = ledgerKind
        self.items = items
        self.appliedBatchID = appliedBatchID
        self.appliedItems = appliedItems
        self.appliedOwnershipBaseline = appliedOwnershipBaseline
        self.appliedPlacementsBaseline = appliedPlacementsBaseline
        self.currentPage = max(1, currentPage)
    }

    private enum CodingKeys: String, CodingKey {
        case id, createdAt, updatedAt, status, locationID, positionLabel
        case ledgerKind, items, appliedBatchID, appliedItems
        case appliedOwnershipBaseline, appliedPlacementsBaseline, currentPage
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
            ?? Date(timeIntervalSince1970: 0)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
            ?? createdAt
        status = try container.decodeIfPresent(
            SweepSessionStatus.self, forKey: .status
        ) ?? .active
        locationID = try container.decodeIfPresent(UUID.self, forKey: .locationID)
        positionLabel = try container.decodeIfPresent(
            String.self, forKey: .positionLabel
        ) ?? ""
        ledgerKind = try container.decodeIfPresent(
            LedgerEntryKind.self, forKey: .ledgerKind
        )
        items = try container.decodeIfPresent(
            [SweepScanItem].self, forKey: .items
        ) ?? []
        appliedBatchID = try container.decodeIfPresent(
            UUID.self, forKey: .appliedBatchID
        )
        appliedItems = try container.decodeIfPresent(
            [SweepScanItem].self, forKey: .appliedItems
        ) ?? []
        appliedOwnershipBaseline = try container.decodeIfPresent(
            [String: Int].self, forKey: .appliedOwnershipBaseline
        )
        appliedPlacementsBaseline = try container.decodeIfPresent(
            [CopyPlacement].self, forKey: .appliedPlacementsBaseline
        )
        currentPage = max(
            1, try container.decodeIfPresent(Int.self, forKey: .currentPage) ?? 1
        )
    }
}

// MARK: - Pull / return lists

public struct PullRequirement: Sendable, Hashable, Identifiable {
    public var id: String { variantID }
    public let variantID: String
    public let displayName: String
    public let quantity: Int

    public init(variantID: String, displayName: String, quantity: Int) {
        self.variantID = variantID
        self.displayName = displayName
        self.quantity = max(0, quantity)
    }
}

public struct PullLine: Sendable, Hashable, Identifiable {
    public var id: String { "\(variantID)|\(locationID?.uuidString ?? "unassigned")|\(positionLabel)" }
    public let variantID: String
    public let displayName: String
    public let locationID: UUID?
    public let positionLabel: String
    public let quantity: Int

    public init(
        variantID: String, displayName: String, locationID: UUID?,
        positionLabel: String, quantity: Int
    ) {
        self.variantID = variantID
        self.displayName = displayName
        self.locationID = locationID
        self.positionLabel = positionLabel
        self.quantity = quantity
    }
}

/// Lines grouped by the place they are pulled from — and, read in
/// reverse after the game, the return list ("put these back here").
public struct PullGroup: Sendable, Hashable, Identifiable {
    public var id: String { locationID?.uuidString ?? "unassigned" }
    public let locationID: UUID?
    public let locationName: String?
    public let lines: [PullLine]
    public var totalCopies: Int { lines.reduce(0) { $0 + $1.quantity } }

    public init(locationID: UUID?, locationName: String?, lines: [PullLine]) {
        self.locationID = locationID
        self.locationName = locationName
        self.lines = lines
    }
}

public struct PullPlan: Sendable, Hashable {
    public let groups: [PullGroup]
    /// Copies the collection cannot supply, per printing.
    public let missing: [PullRequirement]
    public let totalNeeded: Int
    public var totalAllocated: Int { groups.reduce(0) { $0 + $1.totalCopies } }
    public var isComplete: Bool { missing.isEmpty }

    public init(groups: [PullGroup], missing: [PullRequirement], totalNeeded: Int) {
        self.groups = groups
        self.missing = missing
        self.totalNeeded = totalNeeded
    }
}

// MARK: - Backup payload + repository

/// Deep-collection slice of the user-data backup. Every field
/// decodes as empty when absent, so backups written before v1.1
/// restore unchanged and this payload can ride inside the existing
/// backup version as an optional field.
public struct DeepCollectionBackup: Sendable, Hashable, Codable {
    public var locations: [StorageLocation]
    public var placements: [CopyPlacement]
    public var ledger: [LedgerEntry]
    public var priceSnapshots: [PriceSnapshot]
    public var sweepSessions: [SweepScanSession]

    public init(
        locations: [StorageLocation] = [], placements: [CopyPlacement] = [],
        ledger: [LedgerEntry] = [], priceSnapshots: [PriceSnapshot] = [],
        sweepSessions: [SweepScanSession] = []
    ) {
        self.locations = locations
        self.placements = placements
        self.ledger = ledger
        self.priceSnapshots = priceSnapshots
        self.sweepSessions = sweepSessions
    }

    private enum CodingKeys: String, CodingKey {
        case locations, placements, ledger, priceSnapshots, sweepSessions
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        locations = try container.decodeIfPresent([StorageLocation].self, forKey: .locations) ?? []
        placements = try container.decodeIfPresent([CopyPlacement].self, forKey: .placements) ?? []
        ledger = try container.decodeIfPresent([LedgerEntry].self, forKey: .ledger) ?? []
        priceSnapshots = try container.decodeIfPresent(
            [PriceSnapshot].self, forKey: .priceSnapshots
        ) ?? []
        sweepSessions = try container.decodeIfPresent(
            [SweepScanSession].self, forKey: .sweepSessions
        ) ?? []
    }
}

public enum DeepCollectionError: Error, Equatable, Sendable {
    /// An append tried to rewrite an existing ledger entry.
    case appendOnlyConflict(entryID: UUID)
    case insufficientCopies(variantID: String, requested: Int, available: Int)
    case invalidQuantity(Int)
}

/// Persistence boundary for the deep collection. The ledger is
/// append-only at this boundary too: there is deliberately no
/// update/delete for entries, and re-appending an identical entry is
/// an idempotent no-op while a changed one throws.
public protocol DeepCollectionRepository: Sendable {
    func locations() async throws -> [StorageLocation]
    func saveLocation(_ location: StorageLocation) async throws
    func placements() async throws -> [CopyPlacement]
    /// Replaces every placement of one printing (empty = all
    /// unassigned). Other printings are untouched.
    func savePlacements(_ placements: [CopyPlacement], for variantID: String) async throws
    /// Batch form: replaces placements for several printings in one
    /// write (bulk move / sweep apply), never one archive rewrite
    /// per printing.
    func savePlacementsBatch(_ placementsByVariantID: [String: [CopyPlacement]]) async throws
    func ledgerEntries() async throws -> [LedgerEntry]
    func appendLedger(_ entries: [LedgerEntry]) async throws
    func priceSnapshots() async throws -> [PriceSnapshot]
    /// Idempotent by snapshot id: re-capturing a stored price never
    /// duplicates history.
    func appendPriceSnapshots(_ snapshots: [PriceSnapshot]) async throws
    func sweepSessions() async throws -> [SweepScanSession]
    func saveSweepSession(_ session: SweepScanSession) async throws
    func deleteSweepSession(id: UUID) async throws
    func deepCollectionBackup() async throws -> DeepCollectionBackup
    /// Merge (never blind replace): ledger/snapshots union by id,
    /// locations/placements/sessions last-writer-wins by `updatedAt`.
    func mergeDeepCollectionBackup(_ backup: DeepCollectionBackup) async throws
}

extension DeepCollectionRepository {
    public func savePlacementsBatch(
        _ placementsByVariantID: [String: [CopyPlacement]]
    ) async throws {
        for variantID in placementsByVariantID.keys.sorted() {
            try await savePlacements(placementsByVariantID[variantID] ?? [], for: variantID)
        }
    }
}

/// In-memory implementation for previews and tests; same
/// append-only contract as the file archive.
public actor InMemoryDeepCollectionRepository: DeepCollectionRepository {
    private var state = DeepCollectionBackup()

    public init(state: DeepCollectionBackup = DeepCollectionBackup()) {
        self.state = state
    }

    public func locations() -> [StorageLocation] { state.locations }
    public func saveLocation(_ location: StorageLocation) {
        state.locations.removeAll { $0.id == location.id }
        state.locations.append(location)
    }

    public func placements() -> [CopyPlacement] { state.placements }
    public func savePlacements(_ placements: [CopyPlacement], for variantID: String) {
        state.placements.removeAll { $0.variantID == variantID }
        state.placements.append(contentsOf: placements.filter { $0.quantity > 0 })
    }

    public func savePlacementsBatch(
        _ placementsByVariantID: [String: [CopyPlacement]]
    ) {
        for (variantID, placements) in placementsByVariantID {
            state.placements.removeAll { $0.variantID == variantID }
            state.placements.append(contentsOf: placements.filter {
                $0.variantID == variantID && $0.quantity > 0
            })
        }
    }

    public func ledgerEntries() -> [LedgerEntry] { state.ledger }
    public func appendLedger(_ entries: [LedgerEntry]) throws {
        for entry in entries {
            if let existing = state.ledger.first(where: { $0.id == entry.id }) {
                guard existing == entry else {
                    throw DeepCollectionError.appendOnlyConflict(entryID: entry.id)
                }
            } else {
                state.ledger.append(entry)
            }
        }
    }

    public func priceSnapshots() -> [PriceSnapshot] { state.priceSnapshots }
    public func appendPriceSnapshots(_ snapshots: [PriceSnapshot]) {
        let known = Set(state.priceSnapshots.map(\.id))
        state.priceSnapshots.append(contentsOf: snapshots.filter { !known.contains($0.id) })
    }

    public func sweepSessions() -> [SweepScanSession] { state.sweepSessions }
    public func saveSweepSession(_ session: SweepScanSession) {
        state.sweepSessions.removeAll { $0.id == session.id }
        state.sweepSessions.append(session)
    }

    public func deleteSweepSession(id: UUID) {
        state.sweepSessions.removeAll { $0.id == id }
    }

    public func deepCollectionBackup() -> DeepCollectionBackup { state }
    public func mergeDeepCollectionBackup(_ backup: DeepCollectionBackup) throws {
        state = try DeepCollectionMerge.merged(local: state, incoming: backup)
    }
}

/// Shared merge rules (backup restore; the file repository uses the
/// same code so semantics cannot drift).
public enum DeepCollectionMerge {
    public static func merged(
        local: DeepCollectionBackup, incoming: DeepCollectionBackup
    ) throws -> DeepCollectionBackup {
        var result = local
        for location in incoming.locations {
            if let index = result.locations.firstIndex(where: { $0.id == location.id }) {
                if location.updatedAt >= result.locations[index].updatedAt {
                    result.locations[index] = location
                }
            } else {
                result.locations.append(location)
            }
        }
        // Placements merge per printing: the side whose newest
        // placement for that printing is fresher wins wholesale, so a
        // split across binders never interleaves into nonsense.
        let incomingByVariant = Dictionary(grouping: incoming.placements, by: \.variantID)
        for (variantID, incomingPlacements) in incomingByVariant {
            let localNewest = result.placements
                .filter { $0.variantID == variantID }.map(\.updatedAt).max()
            let incomingNewest = incomingPlacements.map(\.updatedAt).max()
            if let incomingNewest, localNewest == nil || incomingNewest >= localNewest! {
                result.placements.removeAll { $0.variantID == variantID }
                result.placements.append(contentsOf: incomingPlacements)
            }
        }
        for entry in incoming.ledger {
            if let existing = result.ledger.first(where: { $0.id == entry.id }) {
                guard existing == entry else {
                    throw DeepCollectionError.appendOnlyConflict(entryID: entry.id)
                }
            } else {
                result.ledger.append(entry)
            }
        }
        let knownSnapshots = Set(result.priceSnapshots.map(\.id))
        result.priceSnapshots.append(
            contentsOf: incoming.priceSnapshots.filter { !knownSnapshots.contains($0.id) }
        )
        for session in incoming.sweepSessions {
            if let index = result.sweepSessions.firstIndex(where: { $0.id == session.id }) {
                if session.updatedAt >= result.sweepSessions[index].updatedAt {
                    result.sweepSessions[index] = session
                }
            } else {
                result.sweepSessions.append(session)
            }
        }
        return result
    }
}
