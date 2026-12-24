import Foundation
import Observation
import PokeTrainerLabDomain

/// v1.1 deep-collection hub state: locations, placements, ledger,
/// price snapshots and sweep sessions over the local archive, with
/// ownership/decks/catalog read from their existing repositories.
@Observable
@MainActor
final class DeepCollectionViewModel {
    private(set) var locations: [StorageLocation] = []
    private(set) var placements: [CopyPlacement] = []
    private(set) var ledger: [LedgerEntry] = []
    private(set) var snapshots: [PriceSnapshot] = []
    private(set) var sessions: [SweepScanSession] = []
    private(set) var ownerships: [CardOwnership] = []
    private(set) var decks: [Deck] = []
    private(set) var summariesByVariantID: [String: CardSummary] = [:]
    private(set) var isLoading = false
    private(set) var isWorking = false
    private(set) var errorMessage: String?
    private(set) var statusMessage: String?
    var selectedDeckID: UUID?

    let useCase = DeepCollectionUseCase()
    var isAvailable: Bool { deepRepository != nil }
    var activeLocations: [StorageLocation] { locations.filter { !$0.isArchived } }
    var archivedLocations: [StorageLocation] { locations.filter(\.isArchived) }
    var locationSummaries: [DeepCollectionUseCase.LocationSummary] {
        useCase.locationSummaries(locations: locations, placements: placements)
    }
    func summary(for location: StorageLocation) -> DeepCollectionUseCase.LocationSummary? {
        locationSummaries.first { $0.location.id == location.id }
    }
    func filteredLocations(
        kind: StorageLocationKind?, query: String, includeArchived: Bool
    ) -> [StorageLocation] {
        useCase.filteredLocations(
            locations, kind: kind, query: query, includeArchived: includeArchived
        )
    }
    func placements(in locationID: UUID) -> [CopyPlacement] {
        placements.filter { $0.locationID == locationID }
            .sorted { (cardName(variantID: $0.variantID), $0.positionLabel)
                < (cardName(variantID: $1.variantID), $1.positionLabel) }
    }
    func coverSummary(for location: StorageLocation) -> CardSummary? {
        location.coverVariantID.flatMap { summariesByVariantID[$0] }
    }
    var costVsValue: [DeepCollectionUseCase.CostVsValue] {
        useCase.costVsValue(
            ledger: ledger, ownerships: ownerships, snapshots: snapshots
        )
    }
    func priceSeries(
        range: DeepCollectionUseCase.PriceHistoryRange
    ) -> [DeepCollectionUseCase.PriceSeriesStats] {
        useCase.priceSeries(snapshots: snapshots, range: range)
    }
    var activeSession: SweepScanSession? {
        sessions.first { $0.status == .active || $0.status == .applying }
    }
    var reconciliations: [LedgerReconciliation] {
        useCase.reconciliations(ownerships: ownerships, entries: ledger)
    }
    var unreconciled: [LedgerReconciliation] {
        reconciliations.filter { !$0.isReconciled }
    }
    var coverage: PriceCoverage {
        useCase.coverage(ownerships: ownerships, snapshots: snapshots)
    }
    var ownedSummaries: [CardSummary] {
        ownerships.filter { $0.copiesCount > 0 }
            .compactMap { summariesByVariantID[$0.variantID] }
            .sorted { $0.name < $1.name }
    }

    private let deepRepository: (any DeepCollectionRepository)?
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let cardPricingRepository: CardPricingRepository?
    private let language: CardLanguage
    private let logger: AppLogger?

    init(
        deepRepository: (any DeepCollectionRepository)?,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository?,
        deckRepository: DeckRepository?,
        cardPricingRepository: CardPricingRepository? = nil,
        language: CardLanguage = .appDefault,
        logger: AppLogger? = nil
    ) {
        self.deepRepository = deepRepository
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.cardPricingRepository = cardPricingRepository
        self.language = language
        self.logger = logger
    }

    func load() async {
        guard let deepRepository else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            async let archive = deepRepository.deepCollectionBackup()
            async let localOwnership = cardOwnershipRepository?.ownerships() ?? []
            async let localDecks = deckRepository?.decks() ?? []
            let snapshot = try await Self.prepareSnapshot(
                archive: archive, ownerships: localOwnership, decks: localDecks, repository: cardRepository,
                pricingRepository: cardPricingRepository
            )
            try Task.checkCancellation()
            locations = snapshot.archive.locations
            placements = snapshot.archive.placements
            ledger = snapshot.archive.ledger
            snapshots = snapshot.archive.priceSnapshots
            sessions = snapshot.archive.sweepSessions
            ownerships = snapshot.ownerships
            decks = snapshot.decks
            summariesByVariantID = snapshot.summaries
            if selectedDeckID == nil { selectedDeckID = decks.first?.id }
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Deep collection load failed: \(error)")
            errorMessage = L10n.Deep.loadError
        }
    }

    private struct Snapshot: Sendable {
        let archive: DeepCollectionBackup
        let ownerships: [CardOwnership]
        let decks: [Deck]
        let summaries: [String: CardSummary]
    }

    private nonisolated static func prepareSnapshot(
        archive: DeepCollectionBackup, ownerships: [CardOwnership], decks: [Deck],
        repository: CardRepository, pricingRepository: CardPricingRepository?
    ) async throws -> Snapshot {
        let interval = PerformanceSignpost.begin("DeepCollection.Snapshot")
        defer { PerformanceSignpost.end("DeepCollection.Snapshot", interval) }
        var sorted = archive
        sorted.locations.sort { ($0.sortOrder, $0.name.lowercased()) < ($1.sortOrder, $1.name.lowercased()) }
        sorted.ledger.sort { ($0.occurredAt, $0.createdAt) < ($1.occurredAt, $1.createdAt) }
        // Previously captured Cardmarket observations may belong to a
        // different physical printing. Preserve the stored archive, but
        // exclude observations for a currently quarantined product family
        // from the collection valuation and history shown to the user.
        if let pricingRepository {
            let cardmarketBaseIDs = Set(sorted.priceSnapshots.lazy
                .filter { $0.source == .tcgdexCardmarket }
                .map { $0.variantID.components(separatedBy: "__")[0] })
            if !cardmarketBaseIDs.isEmpty {
                let latest = try? await pricingRepository.pricing(variantIDs: Array(cardmarketBaseIDs))
                try Task.checkCancellation()
                let unverified = Set((latest ?? []).filter { $0.cardmarketIdentityUnverified == true }.map(\.variantID))
                sorted.priceSnapshots.removeAll { snapshot in
                    snapshot.source == .tcgdexCardmarket
                        && (latest == nil || unverified.contains(snapshot.variantID.components(separatedBy: "__")[0]))
                }
            }
        }
        sorted.priceSnapshots.sort { $0.capturedAt < $1.capturedAt }
        sorted.sweepSessions.sort { $0.updatedAt > $1.updatedAt }
        let ids = Set(ownerships.map(\.variantID))
            .union(archive.ledger.map(\.variantID))
            .union(archive.placements.map(\.variantID))
            .union(archive.locations.compactMap(\.coverVariantID))
            .union(decks.flatMap { $0.cards.map(\.variantID) })
        try Task.checkCancellation()
        let summaries = try await repository.cardSummaries(variantIDs: Array(ids))
        return Snapshot(
            archive: sorted, ownerships: ownerships, decks: decks.sorted { $0.name < $1.name },
            summaries: Dictionary(summaries.map { ($0.identity.variantID, $0) }, uniquingKeysWith: { first, _ in first })
        )
    }

    func cardName(variantID: String) -> String {
        summariesByVariantID[variantID]?.name ?? variantID
    }

    func locationName(_ locationID: UUID?) -> String {
        guard let locationID else { return L10n.Deep.Locations.unassigned }
        return locations.first { $0.id == locationID }?.name
            ?? L10n.Deep.Locations.unassigned
    }

    func copiesInLocation(_ locationID: UUID) -> Int {
        placements.filter { $0.locationID == locationID }.reduce(0) { $0 + $1.quantity }
    }

    // MARK: Locations

    func addLocation(
        name: String, kind: StorageLocationKind, note: String,
        physicalPlace: String = "", coverVariantID: String? = nil,
        targetCopies: Int? = nil, pocketsPerPage: Int? = nil
    ) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let deepRepository else { return }
        await run {
            try await deepRepository.saveLocation(StorageLocation(
                name: trimmed, kind: kind, note: note,
                sortOrder: (locations.map(\.sortOrder).max() ?? -1) + 1,
                physicalPlace: physicalPlace, coverVariantID: coverVariantID,
                targetCopies: targetCopies, pocketsPerPage: pocketsPerPage
            ))
        }
    }

    func updateLocation(_ location: StorageLocation) async {
        guard !location.name.trimmingCharacters(in: .whitespaces).isEmpty,
              let deepRepository else { return }
        var edited = location
        edited.updatedAt = Date()
        await run { try await deepRepository.saveLocation(edited) }
    }

    func unarchiveLocation(_ location: StorageLocation) async {
        guard let deepRepository else { return }
        var restored = location
        restored.archivedAt = nil
        restored.updatedAt = Date()
        await run { try await deepRepository.saveLocation(restored) }
    }

    func archiveLocation(_ location: StorageLocation) async {
        guard let deepRepository else { return }
        var archived = location
        archived.archivedAt = Date()
        archived.updatedAt = Date()
        await run { try await deepRepository.saveLocation(archived) }
    }

    // MARK: Pull / return

    func pullPlan() -> PullPlan? {
        guard let deck = decks.first(where: { $0.id == selectedDeckID }) else {
            return nil
        }
        var requirementsByVariant: [String: PullRequirement] = [:]
        for card in deck.cards where card.quantity > 0 {
            let name = summariesByVariantID[card.variantID]?.name ?? card.variantID
            let existing = requirementsByVariant[card.variantID]?.quantity ?? 0
            requirementsByVariant[card.variantID] = PullRequirement(
                variantID: card.variantID, displayName: name,
                quantity: existing + card.quantity
            )
        }
        return useCase.pullPlan(
            requirements: Array(requirementsByVariant.values),
            placements: placements, locations: activeLocations,
            ownerships: ownerships
        )
    }

    // MARK: Ledger

    /// Records a movement and applies it to ownership/placements in
    /// the same user action. The entry itself is append-only.
    func recordLedger(_ entry: LedgerEntry) async {
        guard let deepRepository, let cardOwnershipRepository else { return }
        await run {
            let owned = ownerships.first { $0.variantID == entry.variantID }?.copiesCount ?? 0
            let ownPlacements = placements.filter { $0.variantID == entry.variantID }
            let application: DeepCollectionUseCase.LedgerApplication
            do {
                application = try useCase.applying(
                    entry: entry, ownedCopies: owned, placements: ownPlacements
                )
            } catch DeepCollectionError.insufficientCopies {
                errorMessage = L10n.Deep.Ledger.insufficient
                return
            }
            try await deepRepository.appendLedger([entry])
            if application.ownedCopies > 0 {
                try await cardOwnershipRepository.save(CardOwnership(
                    variantID: entry.variantID, copiesCount: application.ownedCopies
                ))
            } else {
                try await cardOwnershipRepository.deleteOwnership(for: entry.variantID)
            }
            try await deepRepository.savePlacements(
                application.placements, for: entry.variantID
            )
        }
    }

    func reverseLedger(_ entry: LedgerEntry) async {
        await recordLedger(useCase.reversal(of: entry))
    }

    /// Opening corrections for every discrepancy: aligns the
    /// register to the shelf without touching ownership.
    func alignReconciliations() async {
        guard let deepRepository else { return }
        let corrections = unreconciled.compactMap {
            useCase.openingCorrection(for: $0)
        }
        guard !corrections.isEmpty else { return }
        await run { try await deepRepository.appendLedger(corrections) }
    }

    func searchCards(query: String) async -> [CardSummary] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }
        do {
            let cards = try await cardRepository.cards(
                matchingName: trimmed, language: language
            )
            return Array(cards.prefix(20).map(CardSummary.init(card:)))
        } catch {
            logger?.error("Deep collection card search failed: \(error)")
            return []
        }
    }

    // MARK: Price history

    /// Captures dated snapshots from the pricing already stored on
    /// device (TCGdex Cardmarket/TCGplayer) for owned printings.
    /// No network, no scraping; CardTrader snapshots are captured in
    /// card detail when the user runs that BYOK lookup.
    func captureStoredPrices() async {
        guard let deepRepository, let cardPricingRepository else { return }
        await run {
            let ownedVariantIDs = Set(
                ownerships.filter { $0.copiesCount > 0 }.map(\.variantID)
            )
            let languages = Set(ownedSummaries.map(\.language))
            var captured: [PriceSnapshot] = []
            for pricingLanguage in languages {
                let stored = try await cardPricingRepository.pricing(
                    language: pricingLanguage
                )
                for pricing in stored where ownedVariantIDs.contains(pricing.variantID) {
                    captured.append(contentsOf: useCase.snapshots(from: pricing))
                }
            }
            let before = snapshots.count
            try await deepRepository.appendPriceSnapshots(captured)
            await load()
            statusMessage = L10n.Deep.Prices.captured(
                max(0, snapshots.count - before)
            )
        }
    }

    // MARK: Sweep

    func discardActiveSession() async {
        guard let deepRepository, let session = activeSession else { return }
        await run { try await deepRepository.deleteSweepSession(id: session.id) }
    }

    private func run(_ operation: () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await operation()
            if errorMessage == nil { await load() }
        } catch {
            logger?.error("Deep collection operation failed: \(error)")
            errorMessage = L10n.Deep.saveError
        }
    }
}
