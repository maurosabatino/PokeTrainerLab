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
    private let logger: AppLogger?

    init(
        deepRepository: (any DeepCollectionRepository)?,
        logger: AppLogger? = nil
    ) {
        self.deepRepository = deepRepository
        self.logger = logger
    }

    var isAvailable: Bool { deepRepository != nil }
    var activeLocations: [StorageLocation] { locations.filter { !$0.isArchived } }

    func load(variantIDs: [String]) async {
        guard let deepRepository else { return }
        do {
            locations = try await deepRepository.locations()
            let wanted = Set(variantIDs)
            placements = try await deepRepository.placements()
                .filter { wanted.contains($0.variantID) }
            ledger = try await deepRepository.ledgerEntries()
                .filter { wanted.contains($0.variantID) }
            snapshots = try await deepRepository.priceSnapshots()
                .filter { wanted.contains($0.variantID) }
                .sorted { $0.capturedAt < $1.capturedAt }
            errorMessage = nil
        } catch {
            logger?.error("Card deep collection load failed: \(error)")
            errorMessage = L10n.Deep.loadError
        }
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
            await load(variantIDs: [variantID])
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
            await load(variantIDs: [placement.variantID])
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
            await load(variantIDs: [placement.variantID])
        } catch {
            logger?.error("Placement unassign failed: \(error)")
            errorMessage = L10n.Deep.saveError
        }
    }
}

struct CardDeepCollectionSection: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: CardDeepCollectionViewModel
    @State private var assigningVariant: PokemonCard?

    let variants: [PokemonCard]
    let copiesCount: (PokemonCard) -> Int
    let variantTitle: (PokemonCard) -> String

    init(
        deepRepository: (any DeepCollectionRepository)?,
        variants: [PokemonCard],
        copiesCount: @escaping (PokemonCard) -> Int,
        variantTitle: @escaping (PokemonCard) -> String,
        logger: AppLogger? = nil
    ) {
        self.variants = variants
        self.copiesCount = copiesCount
        self.variantTitle = variantTitle
        _viewModel = State(initialValue: CardDeepCollectionViewModel(
            deepRepository: deepRepository, logger: logger
        ))
    }

    var body: some View {
        if viewModel.isAvailable {
            VStack(alignment: .leading, spacing: PTLSpacing.lg) {
                locationsCard
                if !viewModel.ledger.isEmpty {
                    ledgerCard
                }
                priceHistoryCard
            }
            .task(id: variants.map(\.identity.variantID)) {
                await viewModel.load(
                    variantIDs: variants.map(\.identity.variantID)
                )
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
                                .foregroundStyle(PTLColors.secondaryText)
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
                    .foregroundStyle(PTLColors.secondaryText)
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
                Label(L10n.Deep.Ledger.title, systemImage: "list.bullet.rectangle")
                    .font(.headline)
                ForEach(Array(viewModel.ledger.reversed().prefix(20))) { entry in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.Deep.Ledger.kindLabel(entry.kind))
                                .font(.subheadline.weight(.semibold))
                            Text(verbatim: entry.occurredAt.formatted(
                                date: .abbreviated, time: .omitted
                            ))
                            .font(.caption)
                            .foregroundStyle(PTLColors.secondaryText)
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
                        .foregroundStyle(PTLColors.secondaryText)
                } else {
                    if viewModel.snapshots.count > 1 {
                        Chart(viewModel.snapshots) { snapshot in
                            LineMark(
                                x: .value("Date", snapshot.capturedAt),
                                y: .value("Price", snapshot.amount)
                            )
                            .foregroundStyle(
                                by: .value(
                                    "Source",
                                    L10n.Deep.Prices.sourceLabel(snapshot.source)
                                )
                            )
                            PointMark(
                                x: .value("Date", snapshot.capturedAt),
                                y: .value("Price", snapshot.amount)
                            )
                            .foregroundStyle(
                                by: .value(
                                    "Source",
                                    L10n.Deep.Prices.sourceLabel(snapshot.source)
                                )
                            )
                        }
                        .frame(height: 160)
                    }
                    ForEach(Array(viewModel.snapshots.reversed().prefix(20))) { snapshot in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(L10n.Deep.Prices.sourceLabel(snapshot.source))
                                    .font(.subheadline.weight(.semibold))
                                Text(verbatim: snapshotSubtitle(snapshot))
                                    .font(.caption)
                                    .foregroundStyle(PTLColors.secondaryText)
                            }
                            Spacer()
                            Text(
                                snapshot.amount,
                                format: .currency(code: snapshot.currencyCode)
                            )
                            .font(.subheadline.monospacedDigit())
                        }
                    }
                    Text(L10n.Deep.Prices.cardTraderCacheNote)
                        .font(.caption)
                        .foregroundStyle(PTLColors.secondaryText)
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
                    .foregroundStyle(PTLColors.secondaryText)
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
