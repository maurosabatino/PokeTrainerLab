import Foundation
import Observation
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Debug report on catalog/ownership health with an explicit,
/// user-confirmed ownership repair (merge duplicates, delete orphans).
/// Nothing is repaired automatically on load.
@Observable
@MainActor
final class CatalogHealthViewModel {
    private(set) var report: CatalogHealthReport?
    private(set) var isWorking = false
    private(set) var repairDone = false
    private(set) var errorMessage: String?

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.logger = logger
    }

    var canRepair: Bool {
        guard let report else { return false }
        return !report.duplicateOwnershipIDs.isEmpty || !report.orphanOwnershipIDs.isEmpty
    }

    func load() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            async let cards = cardRepository.cards()
            async let ownerships = cardOwnershipRepository.ownerships()
            let snapshot = try await Self.buildReport(cards: cards, ownerships: ownerships)
            try Task.checkCancellation()
            report = snapshot
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Catalog health load failed: \(error)")
            errorMessage = L10n.Common.errorTitle
        }
    }

    func repairOwnership() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            async let cardsTask = cardRepository.cards()
            async let ownershipTask = cardOwnershipRepository.ownerships()
            let (cards, ownerships) = try await (cardsTask, ownershipTask)
            let plan = await Self.buildRepairPlan(cards: cards, ownerships: ownerships)
            try Task.checkCancellation()
            try await cardOwnershipRepository.saveAll(plan.saves)
            try await cardOwnershipRepository.deleteOwnerships(for: plan.deletions)
            repairDone = true
            report = try await Self.buildReport(cards: cards, ownerships: cardOwnershipRepository.ownerships())
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Ownership repair failed: \(error)")
            errorMessage = L10n.Common.errorTitle
        }
    }
    private nonisolated static func buildReport(cards: [PokemonCard], ownerships: [CardOwnership]) async -> CatalogHealthReport {
        let interval = PerformanceSignpost.begin("Catalog.Health")
        defer { PerformanceSignpost.end("Catalog.Health", interval) }
        return CatalogHealthUseCase().execute(.init(cards: cards, ownerships: ownerships))
    }

    private nonisolated static func buildRepairPlan(
        cards: [PokemonCard], ownerships: [CardOwnership]
    ) async -> OwnershipRepairUseCase.Plan {
        OwnershipRepairUseCase().plan(cards: cards, ownerships: ownerships)
    }

}

struct CatalogHealthSection: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: CatalogHealthViewModel
    @State private var showRepairConfirmation = false
    @State private var request: UUID?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(initialValue: CatalogHealthViewModel(
            cardRepository: cardRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            logger: logger
        ))
    }

    var body: some View {
        Section {
            Button(L10n.Settings.Debug.catalogHealth, systemImage: "stethoscope") { request = UUID() }
                .disabled(viewModel.isWorking)
            if let report = viewModel.report {
                LabeledContent(
                    L10n.Settings.Debug.duplicateCards,
                    value: "\(report.duplicateCardIDs.count)"
                )
                LabeledContent(
                    L10n.Settings.Debug.withoutDex,
                    value: "\(report.pokemonCardsWithoutDexID)"
                )
                LabeledContent(
                    L10n.Settings.Debug.duplicateOwnership,
                    value: "\(report.duplicateOwnershipIDs.count)"
                )
                LabeledContent(
                    L10n.Settings.Debug.orphanOwnership,
                    value: "\(report.orphanOwnershipIDs.count)"
                )
                if report.isHealthy {
                    Label(L10n.Settings.Debug.catalogHealthy, systemImage: "checkmark.circle")
                        .foregroundStyle(appTheme.palette.successText)
                }
                if viewModel.canRepair {
                    Button(L10n.Settings.Debug.repairOwnership) {
                        showRepairConfirmation = true
                    }
                    .disabled(viewModel.isWorking)
                }
                if viewModel.repairDone {
                    Label(L10n.Settings.Debug.repairDone, systemImage: "checkmark.circle")
                        .foregroundStyle(appTheme.palette.successText)
                }
            } else if viewModel.isWorking {
                ProgressView()
            }
            if let errorMessage = viewModel.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(appTheme.palette.warning)
            }
        }
        .task(id: request) {
            guard request != nil else { return }
            await viewModel.load()
        }
        .confirmationDialog(
            L10n.Settings.Debug.repairOwnership,
            isPresented: $showRepairConfirmation
        ) {
            Button(L10n.Settings.Debug.repairOwnership, role: .destructive) {
                Task { await viewModel.repairOwnership() }
            }
            Button(L10n.Common.cancel, role: .cancel) {}
        }
    }
}
