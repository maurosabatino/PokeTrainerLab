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
            report = CatalogHealthUseCase().execute(.init(
                cards: try await cardRepository.cards(),
                ownerships: try await cardOwnershipRepository.ownerships()
            ))
            errorMessage = nil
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
            let cards = try await cardRepository.cards()
            let ownerships = try await cardOwnershipRepository.ownerships()
            let plan = OwnershipRepairUseCase().plan(cards: cards, ownerships: ownerships)
            for row in plan.saves {
                try await cardOwnershipRepository.save(row)
            }
            for variantID in plan.deletions {
                try await cardOwnershipRepository.deleteOwnership(for: variantID)
            }
            repairDone = true
            report = CatalogHealthUseCase().execute(.init(
                cards: cards,
                ownerships: try await cardOwnershipRepository.ownerships()
            ))
        } catch {
            logger?.error("Ownership repair failed: \(error)")
            errorMessage = L10n.Common.errorTitle
        }
    }
}

struct CatalogHealthSection: View {
    @State private var viewModel: CatalogHealthViewModel
    @State private var showRepairConfirmation = false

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
        Section(L10n.Settings.Debug.catalogHealth) {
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
                        .foregroundStyle(PTLColors.successText)
                }
                if viewModel.canRepair {
                    Button(L10n.Settings.Debug.repairOwnership) {
                        showRepairConfirmation = true
                    }
                    .disabled(viewModel.isWorking)
                }
                if viewModel.repairDone {
                    Label(L10n.Settings.Debug.repairDone, systemImage: "checkmark.circle")
                        .foregroundStyle(PTLColors.successText)
                }
            } else if viewModel.isWorking {
                ProgressView()
            }
            if let errorMessage = viewModel.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(PTLColors.warning)
            }
        }
        .task { await viewModel.load() }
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
