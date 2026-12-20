import Charts
import Foundation
import Observation
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// v1.1 per-card deep collection: where the copies of each printing
/// live (split/move/unassign), its ledger history and its dated
/// price history (table + chart, gaps stay gaps).
@Observable
@MainActor
final class CardDeepCollectionViewModel {
    private(set) var locations: [StorageLocation] = []
    private(set) var placements: [CopyPlacement] = []
    private(set) var ledger: [LedgerEntry] = []
    private(set) var snapshots: [PriceSnapshot] = []
    private(set) var errorMessage: String?

    let useCase = DeepCollectionUseCase()
    private let deepRepository: (any DeepCollectionRepository)?
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let logger: AppLogger?
    /// Every variant this section shows. Reloads after an action
    /// must use the full set: reloading only the touched variant
    /// used to blank the other printings' placements/ledger/prices.
    private var loadedVariantIDs: [String] = []

    init(
        deepRepository: (any DeepCollectionRepository)?,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        logger: AppLogger? = nil
    ) {
        self.deepRepository = deepRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.logger = logger
    }

    var isAvailable: Bool { deepRepository != nil }
    var activeLocations: [StorageLocation] { locations.filter { !$0.isArchived } }

    func load(variantIDs: [String]) async {
        loadedVariantIDs = variantIDs
        guard let deepRepository else { return }
        do {
            let snapshot = try await Self.loadCardHistory(repository: deepRepository, wanted: Set(variantIDs))
            guard !Task.isCancelled, loadedVariantIDs == variantIDs else { return }
            locations = snapshot.locations
            placements = snapshot.placements
            ledger = snapshot.ledger
            snapshots = snapshot.priceSnapshots
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, loadedVariantIDs == variantIDs else { return }
            logger?.error("Card deep collection load failed: \(error)")
            errorMessage = L10n.Deep.loadError
        }
    }

    @concurrent
    private nonisolated static func loadCardHistory(
        repository: any DeepCollectionRepository, wanted: Set<String>
    ) async throws -> DeepCollectionBackup {
        let interval = PerformanceSignpost.begin("CardDetail.History")
        defer { PerformanceSignpost.end("CardDetail.History", interval) }
        var snapshot = try await repository.deepCollectionBackup()
        try Task.checkCancellation()
        snapshot.locations.sort { ($0.sortOrder, $0.name.lowercased()) < ($1.sortOrder, $1.name.lowercased()) }
        snapshot.placements = snapshot.placements.filter { wanted.contains($0.variantID) }
        snapshot.ledger = snapshot.ledger.filter { wanted.contains($0.variantID) }
            .sorted { ($0.occurredAt, $0.createdAt) < ($1.occurredAt, $1.createdAt) }
        snapshot.priceSnapshots = snapshot.priceSnapshots.filter { wanted.contains($0.variantID) }
            .sorted { $0.capturedAt < $1.capturedAt }
        return snapshot
    }

    func locationName(_ locationID: UUID) -> String {
        locations.first { $0.id == locationID }?.name ?? L10n.Deep.Locations.unassigned
    }

    func assign(
        variantID: String, ownedCopies: Int, locationID: UUID,
        positionLabel: String, quantity: Int
    ) async {
        guard let deepRepository else { return }
        do {
            let own = placements.filter { $0.variantID == variantID }
            let updated = try useCase.assigning(
                placements: own, variantID: variantID, ownedCopies: ownedCopies,
                locationID: locationID, positionLabel: positionLabel,
                quantity: quantity
            )
            try await deepRepository.savePlacements(updated, for: variantID)
            await load(variantIDs: loadedVariantIDs)
        } catch {
            logger?.error("Placement assign failed: \(error)")
            errorMessage = L10n.Deep.saveError
        }
    }

    func move(placement: CopyPlacement, toLocationID: UUID, quantity: Int) async {
        guard let deepRepository else { return }
        do {
            let own = placements.filter { $0.variantID == placement.variantID }
            let updated = try useCase.moving(
                placements: own, placementID: placement.id,
                toLocationID: toLocationID,
                positionLabel: placement.positionLabel, quantity: quantity
            )
            try await deepRepository.savePlacements(updated, for: placement.variantID)
            await load(variantIDs: loadedVariantIDs)
        } catch {
            logger?.error("Placement move failed: \(error)")
            errorMessage = L10n.Deep.saveError
        }
    }

    func unassign(placement: CopyPlacement, quantity: Int) async {
        guard let deepRepository else { return }
        do {
            let own = placements.filter { $0.variantID == placement.variantID }
            let updated = try useCase.unassigning(
                placements: own, placementID: placement.id, quantity: quantity
            )
            try await deepRepository.savePlacements(updated, for: placement.variantID)
            await load(variantIDs: loadedVariantIDs)
        } catch {
            logger?.error("Placement unassign failed: \(error)")
            errorMessage = L10n.Deep.saveError
        }
    }

    /// Ledger CTA from card detail: appends the entry and applies
    /// it to ownership/placements, same contract as the hub.
    func recordLedger(_ entry: LedgerEntry, ownedCopies: Int) async {
        guard let deepRepository, let cardOwnershipRepository else { return }
        do {
            let own = placements.filter { $0.variantID == entry.variantID }
            let application = try useCase.applying(
                entry: entry, ownedCopies: ownedCopies, placements: own
            )
            try await deepRepository.appendLedger([entry])
            if application.ownedCopies > 0 {
                try await cardOwnershipRepository.save(CardOwnership(
                    variantID: entry.variantID,
                    copiesCount: application.ownedCopies
                ))
            } else {
                try await cardOwnershipRepository.deleteOwnership(
                    for: entry.variantID
                )
            }
            try await deepRepository.savePlacements(
                application.placements, for: entry.variantID
            )
            await load(variantIDs: loadedVariantIDs)
        } catch DeepCollectionError.insufficientCopies {
            errorMessage = L10n.Deep.Ledger.insufficient
        } catch {
            logger?.error("Card ledger record failed: \(error)")
            errorMessage = L10n.Deep.saveError
        }
    }

    func series(
        range: DeepCollectionUseCase.PriceHistoryRange
    ) -> [DeepCollectionUseCase.PriceSeriesStats] {
        useCase.priceSeries(snapshots: snapshots, range: range)
    }

    func costVsValue(
        ownerships: [CardOwnership]
    ) -> [DeepCollectionUseCase.CostVsValue] {
        useCase.costVsValue(
            ledger: ledger, ownerships: ownerships, snapshots: snapshots
        )
    }
}

struct CardDeepCollectionSection: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: CardDeepCollectionViewModel
    @State private var assigningVariant: PokemonCard?
    @State private var ledgerVariant: PokemonCard?
    @State private var priceRange: DeepCollectionUseCase.PriceHistoryRange = .days90

    let variants: [PokemonCard]
    let copiesCount: (PokemonCard) -> Int
    let variantTitle: (PokemonCard) -> String

    init(
        deepRepository: (any DeepCollectionRepository)?,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        variants: [PokemonCard],
        copiesCount: @escaping (PokemonCard) -> Int,
        variantTitle: @escaping (PokemonCard) -> String,
        logger: AppLogger? = nil
    ) {
        self.variants = variants
        self.copiesCount = copiesCount
        self.variantTitle = variantTitle
        _viewModel = State(initialValue: CardDeepCollectionViewModel(
            deepRepository: deepRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            logger: logger
        ))
    }

    var body: some View {
        if viewModel.isAvailable {
            VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                locationsCard
                ledgerCard
                priceHistoryCard
            }
            .task(id: variants.map(\.identity.variantID)) {
                await viewModel.load(
                    variantIDs: variants.map(\.identity.variantID)
                )
            }
            .sheet(item: $ledgerVariant) { variant in
                CardLedgerEntrySheet(
                    variantID: variant.identity.variantID,
                    variantTitle: variantTitle(variant),
                    locations: viewModel.activeLocations
                ) { entry in
                    Task {
                        await viewModel.recordLedger(
                            entry, ownedCopies: copiesCount(variant)
                        )
                    }
                }
            }
            .sheet(item: $assigningVariant) { variant in
                AssignPlacementSheet(
                    locations: viewModel.activeLocations,
                    maxQuantity: max(0, viewModel.useCase.unassignedCopies(
                        placements: viewModel.placements,
                        variantID: variant.identity.variantID,
                        ownedCopies: copiesCount(variant)
                    ))
                ) { locationID, positionLabel, quantity in
                    Task {
                        await viewModel.assign(
                            variantID: variant.identity.variantID,
                            ownedCopies: copiesCount(variant),
                            locationID: locationID,
                            positionLabel: positionLabel,
                            quantity: quantity
                        )
                    }
                }
            }
        }
    }

    private var locationsCard: some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Label(L10n.Deep.Locations.whereIsIt, systemImage: "tray.full")
                    .font(.headline)
                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.warning)
                }
                ForEach(variants) { variant in
                    variantPlacements(variant)
                }
            }
        }
    }

    @ViewBuilder
    private func variantPlacements(_ variant: PokemonCard) -> some View {
        let owned = copiesCount(variant)
        let own = viewModel.placements.filter {
            $0.variantID == variant.identity.variantID
        }
        let unassigned = viewModel.useCase.unassignedCopies(
            placements: viewModel.placements,
            variantID: variant.identity.variantID, ownedCopies: owned
        )
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            HStack {
                Text(verbatim: variantTitle(variant))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if unassigned > 0, !viewModel.activeLocations.isEmpty {
                    Button(L10n.Deep.Locations.assign) {
                        assigningVariant = variant
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            ForEach(own) { placement in
                HStack(spacing: PTLSpacing.sm) {
                    Image(systemName: "mappin.circle")
                        .foregroundStyle(appTheme.palette.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: viewModel.locationName(placement.locationID))
                            .font(.subheadline)
                        if !placement.positionLabel.isEmpty {
                            Text(verbatim: placement.positionLabel)
                                .font(.caption)
                                .foregroundStyle(appTheme.palette.textSecondary)
                        }
                    }
                    Spacer()
                    Text(verbatim: "×\(placement.quantity)")
                        .font(.subheadline.monospacedDigit())
                    Menu {
                        ForEach(viewModel.activeLocations.filter {
                            $0.id != placement.locationID
                        }) { location in
                            Button {
                                Task {
                                    await viewModel.move(
                                        placement: placement,
                                        toLocationID: location.id,
                                        quantity: placement.quantity
                                    )
                                }
                            } label: {
                                Label(
                                    "\(L10n.Deep.Locations.move): \(location.name)",
                                    systemImage: "arrow.right.circle"
                                )
                            }
                        }
                        Button(role: .destructive) {
                            Task {
                                await viewModel.unassign(
                                    placement: placement,
                                    quantity: placement.quantity
                                )
                            }
                        } label: {
                            Label(L10n.Deep.Locations.unassign, systemImage: "tray")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel(L10n.Common.moreActions)
                }
            }
            if unassigned > 0 {
                Text(L10n.Deep.Locations.unassignedCopies(unassigned))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            } else if unassigned < 0 {
                Text(L10n.Deep.Locations.overAssigned)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appTheme.palette.warning)
            }
        }
    }

    private var ledgerCard: some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                HStack {
                    Label(L10n.Deep.Ledger.title, systemImage: "list.bullet.rectangle")
                        .font(.headline)
                    Spacer()
                    Menu {
                        ForEach(variants) { variant in
                            Button {
                                ledgerVariant = variant
                            } label: {
                                Text(verbatim: variantTitle(variant))
                            }
                        }
                    } label: {
                        Label(
                            L10n.Deep.Ledger.addForCard,
                            systemImage: "plus.circle"
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                }
                if viewModel.ledger.isEmpty {
                    Text(L10n.Deep.Ledger.empty)
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                ForEach(Array(viewModel.ledger.reversed().prefix(20))) { entry in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.Deep.Ledger.kindLabel(entry.kind))
                                .font(.subheadline.weight(.semibold))
                            Text(verbatim: entry.occurredAt.formatted(
                                date: .abbreviated, time: .omitted
                            ))
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                        }
                        Spacer()
                        if let total = entry.totalPrice,
                           let currency = entry.currencyCode {
                            Text(total, format: .currency(code: currency))
                                .font(.subheadline.monospacedDigit())
                        }
                        Text(verbatim: entry.signedQuantity > 0
                            ? "+\(entry.signedQuantity)" : "\(entry.signedQuantity)")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                }
            }
        }
    }

    private var priceHistoryCard: some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Label(L10n.Deep.Prices.history, systemImage: "chart.line.uptrend.xyaxis")
                    .font(.headline)
                if viewModel.snapshots.isEmpty {
                    Text(L10n.Deep.Prices.empty)
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                } else {
                    Picker(L10n.Deep.Prices.range, selection: $priceRange) {
                        ForEach(
                            DeepCollectionUseCase.PriceHistoryRange.allCases,
                            id: \.self
                        ) { range in
                            Text(L10n.Deep.Prices.rangeLabel(range)).tag(range)
                        }
                    }
                    .pickerStyle(.segmented)
                    let series = viewModel.series(range: priceRange)
                    if series.contains(where: { $0.points.count > 1 }) {
                        // One line per homogeneous series (source +
                        // currency + variant/language/condition);
                        // actual points only, gaps are not bridged
                        // by interpolation or carry-forward.
                        Chart {
                            ForEach(series) { one in
                                ForEach(one.points) { snapshot in
                                    LineMark(
                                        x: .value("Date", snapshot.capturedAt),
                                        y: .value("Price", snapshot.amount),
                                        series: .value("Series", one.id)
                                    )
                                    .foregroundStyle(by: .value(
                                        "Source",
                                        L10n.Deep.Prices.sourceLabel(one.source)
                                            + " " + one.currencyCode
                                    ))
                                    PointMark(
                                        x: .value("Date", snapshot.capturedAt),
                                        y: .value("Price", snapshot.amount)
                                    )
                                    .foregroundStyle(by: .value(
                                        "Source",
                                        L10n.Deep.Prices.sourceLabel(one.source)
                                            + " " + one.currencyCode
                                    ))
                                }
                            }
                        }
                        .frame(height: 160)
                    }
                    ForEach(series) { one in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: L10n.Deep.Prices.sourceLabel(one.source)
                                + " · " + one.currencyCode
                                + (one.variantLabel.map { " · " + $0 } ?? ""))
                                .font(.subheadline.weight(.semibold))
                            if let minimum = one.minimum,
                               let maximum = one.maximum,
                               let last = one.last {
                                Text(L10n.Deep.Prices.stats(
                                    min: minimum.formatted(
                                        .currency(code: one.currencyCode)
                                    ),
                                    max: maximum.formatted(
                                        .currency(code: one.currencyCode)
                                    ),
                                    change: (one.change ?? 0).formatted(
                                        .currency(code: one.currencyCode)
                                    )
                                ))
                                .font(.caption.monospacedDigit())
                                Text(verbatim: last.amount.formatted(
                                    .currency(code: one.currencyCode)
                                ) + " · " + last.capturedAt.formatted(
                                    date: .abbreviated, time: .shortened
                                ))
                                .font(.caption)
                                .foregroundStyle(appTheme.palette.textSecondary)
                            }
                            Text(L10n.Deep.Prices.seriesPoints(one.points.count))
                                .font(.caption2)
                                .foregroundStyle(appTheme.palette.textSecondary)
                        }
                    }
                    ForEach(viewModel.costVsValue(ownerships: variants.map {
                        CardOwnership(
                            variantID: $0.identity.variantID,
                            copiesCount: copiesCount($0)
                        )
                    })) { row in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.Deep.Prices.costVsValue)
                                .font(.subheadline.weight(.semibold))
                            LabeledContent(L10n.Deep.Prices.netCost) {
                                Text(
                                    row.netCost,
                                    format: .currency(code: row.currencyCode)
                                )
                                .monospacedDigit()
                            }
                            LabeledContent(L10n.Deep.Prices.currentValue) {
                                Text(
                                    row.currentValue,
                                    format: .currency(code: row.currencyCode)
                                )
                                .monospacedDigit()
                            }
                            LabeledContent(L10n.Deep.Prices.delta) {
                                Text(
                                    row.delta,
                                    format: .currency(code: row.currencyCode)
                                )
                                .monospacedDigit()
                            }
                            if !row.isComplete {
                                Text(L10n.Deep.Prices.partial)
                                    .font(.caption2)
                                    .foregroundStyle(appTheme.palette.textSecondary)
                            }
                        }
                        .font(.subheadline)
                    }
                    Text(L10n.Deep.Prices.cardTraderCacheNote)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
        }
    }

    private func snapshotSubtitle(_ snapshot: PriceSnapshot) -> String {
        var parts = [snapshot.capturedAt.formatted(
            date: .abbreviated, time: .shortened
        )]
        if let language = snapshot.languageCode { parts.append(language) }
        if let condition = snapshot.condition { parts.append(condition) }
        if let variant = snapshot.variantLabel { parts.append(variant) }
        return parts.joined(separator: " · ")
    }
}

private struct AssignPlacementSheet: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss
    @State private var locationID: UUID?
    @State private var positionLabel = ""
    @State private var quantity = 1
    let locations: [StorageLocation]
    let maxQuantity: Int
    let onSave: (UUID, String, Int) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Picker(L10n.Deep.Locations.title, selection: $locationID) {
                    ForEach(locations) { location in
                        Text(verbatim: location.name).tag(Optional(location.id))
                    }
                }
                TextField(L10n.Deep.Locations.position, text: $positionLabel)
                Text(L10n.Deep.Locations.positionHint)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                Stepper(value: $quantity, in: 1...max(1, maxQuantity)) {
                    LabeledContent(L10n.Deep.Ledger.quantity) {
                        Text(quantity, format: .number).monospacedDigit()
                    }
                }
            }
            .navigationTitle(L10n.Deep.Locations.assign)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) {
                        if let locationID {
                            onSave(locationID, positionLabel, quantity)
                        }
                        dismiss()
                    }
                    .disabled(locationID == nil)
                }
            }
            .task {
                if locationID == nil { locationID = locations.first?.id }
                quantity = max(1, maxQuantity)
            }
        }
    }
}

private struct CardLedgerEntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var kind: LedgerEntryKind = .purchase
    @State private var quantity = 1
    @State private var unitPriceText = ""
    @State private var counterparty = ""
    @State private var locationID: UUID?
    @State private var positionLabel = ""
    let variantID: String
    let variantTitle: String
    let locations: [StorageLocation]
    let onSave: (LedgerEntry) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(verbatim: variantTitle)
                        .font(.subheadline.weight(.semibold))
                    Picker(L10n.Deep.Ledger.kind, selection: $kind) {
                        ForEach(LedgerEntryKind.allCases, id: \.self) { kind in
                            Text(L10n.Deep.Ledger.kindLabel(kind)).tag(kind)
                        }
                    }
                    Stepper(
                        value: $quantity,
                        in: kind == .correction ? -99...99 : 1...999
                    ) {
                        LabeledContent(L10n.Deep.Ledger.quantity) {
                            Text(quantity, format: .number).monospacedDigit()
                        }
                    }
                    TextField(L10n.Deep.Ledger.unitPrice, text: $unitPriceText)
                        .keyboardType(.decimalPad)
                    TextField(L10n.Deep.Ledger.counterparty, text: $counterparty)
                    Picker(L10n.Deep.Locations.title, selection: $locationID) {
                        Text(L10n.Deep.Locations.unassigned).tag(UUID?.none)
                        ForEach(locations) { location in
                            Text(verbatim: location.name)
                                .tag(Optional(location.id))
                        }
                    }
                    TextField(L10n.Deep.Locations.position, text: $positionLabel)
                }
            }
            .navigationTitle(L10n.Deep.Ledger.addForCard)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) {
                        let price = Double(unitPriceText
                            .replacingOccurrences(of: ",", with: "."))
                        onSave(LedgerEntry(
                            variantID: variantID, kind: kind, quantity: quantity,
                            unitPrice: price,
                            currencyCode: price == nil ? nil : "EUR",
                            counterparty: counterparty,
                            locationID: locationID,
                            positionLabel: positionLabel
                        ))
                        dismiss()
                    }
                    .disabled(quantity == 0)
                }
            }
        }
    }
}
