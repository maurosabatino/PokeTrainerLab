import PokeTrainerLabDomain
import SwiftUI
import UIKit
import PokeTrainerLabDesignSystem

/// Scanner sheet: camera recognition when VisionKit is available on this
/// device, manual search otherwise (simulator, unsupported hardware,
/// camera permission denied). A recognized card is only a proposal — the
/// confirmation step is where the user adds it to the collection or a
/// deck; nothing is ever added automatically.
struct CardScannerView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.deepCollectionRepository) private var deepCollectionRepository
    @State private var viewModel: CardScannerViewModel
    @State private var showsManualSearch = false

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        preferredLanguage: CardLanguage? = nil,
        logger: AppLogger? = nil,
        startsInSweepMode: Bool = false
    ) {
        _viewModel = State(
            initialValue: CardScannerViewModel(
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
                preferredLanguage: preferredLanguage,
                startsInSweepMode: startsInSweepMode,
                logger: logger
            )
        )
    }

    var body: some View {
        NavigationStack {
            content
                .background(appTheme.palette.background)
                .navigationTitle(L10n.CardScanner.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.CardScanner.close) { dismiss() }
                    }
                }
                .task {
                    viewModel.configure(deepRepository: deepCollectionRepository)
                    await viewModel.prepare()
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.phase {
        case .checking:
            PTLStateView(PTLStateContent(kind: .loading, title: L10n.Common.loading))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .scanning:
            scanningContent
        case .confirming:
            confirmationContent
        case .unavailable:
            fallbackContent(
                title: L10n.CardScanner.unavailableTitle,
                description: L10n.CardScanner.unavailableDescription,
                showsSettingsButton: false
            )
        case .permissionDenied:
            fallbackContent(
                title: L10n.CardScanner.deniedTitle,
                description: L10n.CardScanner.deniedDescription,
                showsSettingsButton: true
            )
        }
    }

    // MARK: - Scanning

    private var scanningContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                DataScannerRepresentable(viewModel: viewModel, isActive: viewModel.isScanningActive)
                    .frame(height: 400)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                Text(L10n.CardScanner.hint)
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
                if let candidate = viewModel.candidateMatches.first {
                    candidateBanner(candidate)
                }
                if let successMessage = viewModel.successMessage {
                    Text(successMessage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appTheme.palette.successText)
                }
                manualSearchSection
                sweepSection
            }
            .padding(PTLSpacing.md)
        }
    }

    private func candidateBanner(_ candidate: ScannedCardMatch) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            matchSummary(candidate)
            Spacer()
            Button(L10n.CardScanner.useCandidate) {
                Task { await viewModel.useCandidate() }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(PTLSpacing.sm)
        .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    // MARK: - Confirmation

    private var confirmationContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                Text(L10n.CardScanner.confirmTitle)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)
                Text(L10n.CardScanner.confirmDescription)
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
                ForEach(viewModel.matches) { match in
                    matchRow(match)
                }
                if let successMessage = viewModel.successMessage {
                    Text(successMessage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appTheme.palette.successText)
                }
                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.danger)
                }
                if viewModel.isSweepMode {
                    Button {
                        Task { await viewModel.enqueueSelectedForSweep() }
                    } label: {
                        Label(L10n.Deep.Sweep.addToQueue, systemImage: "rectangle.stack.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isSaving || viewModel.selectedMatch == nil)
                } else {
                    Button {
                        Task { await viewModel.addSelectedToCollection() }
                    } label: {
                        Label(L10n.CardScanner.addToCollection, systemImage: "plus.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isSaving || viewModel.selectedMatch == nil)
                }
                deckSection
                sweepSection
                Button(L10n.CardScanner.resume) {
                    viewModel.resumeScanning()
                }
                .frame(maxWidth: .infinity)
            }
            .padding(PTLSpacing.md)
        }
    }

    private var deckSection: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(L10n.CardScanner.chooseDeck)
                .font(.headline)
                .foregroundStyle(appTheme.palette.textPrimary)
            if viewModel.decks.isEmpty {
                Text(L10n.CardScanner.noDecks)
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
            } else {
                ForEach(viewModel.decks) { deck in
                    Button {
                        Task { await viewModel.addSelectedToDeck(deck) }
                    } label: {
                        Label(
                            L10n.CardScanner.addToDeck(deckName: deck.name),
                            systemImage: "rectangle.stack.badge.plus"
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                    .disabled(viewModel.isSaving || viewModel.selectedMatch == nil)
                }
            }
        }
    }

    private func matchRow(_ match: ScannedCardMatch) -> some View {
        let isSelected = viewModel.selectedMatch?.id == match.id
        return Button {
            viewModel.selectMatch(id: match.id)
        } label: {
            HStack(spacing: PTLSpacing.sm) {
                CardThumbnailImageView(card: match.card, bucket: .rowThumbnail)
                    .frame(width: 44)
                    .aspectRatio(0.716, contentMode: .fit)
                matchSummary(match)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(appTheme.palette.accent(for: appTheme))
                        .accessibilityLabel(L10n.Common.Accessibility.selected)
                }
            }
            .padding(PTLSpacing.sm)
            .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(appTheme.palette.accent(for: appTheme), lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func matchSummary(_ match: ScannedCardMatch) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(match.card.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
            Text(verbatim: "\(match.card.setAbbreviation) · \(match.card.collectorNumber.full)")
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            Text(confidenceLabel(match.confidence))
                .font(.caption2)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    private func confidenceLabel(_ confidence: ScannedCardMatch.Confidence) -> String {
        switch confidence {
        case .setNumberAndName, .setAndNumber:
            L10n.CardScanner.confidenceCode
        case .numberAndName:
            L10n.CardScanner.confidenceNumberName
        case .nameOnly:
            L10n.CardScanner.confidenceNameOnly
        }
    }

    // MARK: - Manual fallback

    private func fallbackContent(
        title: String,
        description: String,
        showsSettingsButton: Bool
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                PTLStateView(
                    PTLStateContent(
                        kind: .empty,
                        title: title,
                        message: description,
                        systemImage: "camera.metering.unknown"
                    )
                )
                if showsSettingsButton {
                    Button(L10n.CardScanner.openSettings) {
                        openAppSettings()
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                }
                manualSearchSection
                sweepSection
            }
            .padding(PTLSpacing.md)
        }
    }

    // MARK: - Sweep scan queue (v1.1)

    @ViewBuilder
    private var sweepSection: some View {
        if viewModel.canSweep {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Toggle(
                    L10n.Deep.Sweep.title,
                    isOn: Binding(
                        get: { viewModel.isSweepMode },
                        set: { viewModel.setSweepMode($0) }
                    )
                )
                .font(.headline)
                if viewModel.isSweepMode {
                    Text(L10n.Deep.Sweep.hint)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    sweepTargetPickers
                    if let session = viewModel.sweepSession, !session.items.isEmpty {
                        HStack(spacing: PTLSpacing.sm) {
                            Text(L10n.Deep.Sweep.queueSummary(
                                confirmed: session.confirmedCopies,
                                pending: session.pendingCount
                            ))
                            .font(.subheadline.weight(.semibold))
                            if session.pendingCount > 0 {
                                Text(L10n.Deep.Sweep.pendingBadge(
                                    session.pendingCount
                                ))
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    appTheme.palette.warning.opacity(0.2),
                                    in: Capsule()
                                )
                                .foregroundStyle(appTheme.palette.warning)
                            }
                            Spacer()
                            Text(L10n.Deep.Sweep.page(session.currentPage))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(appTheme.palette.textSecondary)
                        }
                        if session.pendingCount > 0 {
                            Text(L10n.Deep.Sweep.pendingPreserved)
                                .font(.caption)
                                .foregroundStyle(appTheme.palette.textSecondary)
                        }
                        ForEach(session.items) { item in
                            sweepItemRow(item)
                        }
                        HStack(spacing: PTLSpacing.sm) {
                            Button(L10n.Deep.Sweep.undoLast) {
                                Task { await viewModel.undoLastSweepSighting() }
                            }
                            .buttonStyle(.bordered)
                            Spacer()
                            Button(role: .destructive) {
                                Task { await viewModel.discardSweepSession() }
                            } label: {
                                Text(L10n.Deep.Sweep.discard)
                            }
                            .buttonStyle(.bordered)
                        }
                        if session.appliedBatchID != nil {
                            Button {
                                Task { await viewModel.undoAppliedSweepBatch() }
                            } label: {
                                Label(L10n.Deep.Sweep.undoBatch, systemImage: "arrow.uturn.backward")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .disabled(viewModel.isSaving)
                        }
                        if session.status != .completed {

                            Button {
                                Task { await viewModel.applySweepSession() }
                            } label: {
                                Label(L10n.Deep.Sweep.apply, systemImage: "checkmark.circle.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(viewModel.isSaving
                                || (session.confirmedItems.isEmpty
                                    && session.status != .applying))
                        }
                    } else {
                        Text(L10n.Deep.Sweep.queueEmpty)
                            .font(.subheadline)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
            }
            .padding(PTLSpacing.sm)
            .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private var sweepTargetPickers: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Picker(
                L10n.Deep.Sweep.target,
                selection: Binding(
                    get: { viewModel.sweepSession?.locationID },
                    set: { locationID in
                        Task {
                            await viewModel.setSweepTarget(
                                locationID: locationID,
                                positionLabel: viewModel.sweepSession?.positionLabel ?? "",
                                ledgerKind: viewModel.sweepSession?.ledgerKind
                            )
                        }
                    }
                )
            ) {
                Text(L10n.Deep.Sweep.noTarget).tag(UUID?.none)
                ForEach(viewModel.sweepLocations) { location in
                    Text(verbatim: location.name).tag(Optional(location.id))
                }
            }
            Picker(
                L10n.Deep.Sweep.ledgerKind,
                selection: Binding(
                    get: { viewModel.sweepSession?.ledgerKind },
                    set: { ledgerKind in
                        Task {
                            await viewModel.setSweepTarget(
                                locationID: viewModel.sweepSession?.locationID,
                                positionLabel: viewModel.sweepSession?.positionLabel ?? "",
                                ledgerKind: ledgerKind
                            )
                        }
                    }
                )
            ) {
                Text(L10n.Deep.Sweep.noLedger).tag(LedgerEntryKind?.none)
                ForEach(
                    [LedgerEntryKind.purchase, .productPull, .giftIn, .tradeIn],
                    id: \.self
                ) { kind in
                    Text(L10n.Deep.Ledger.kindLabel(kind)).tag(Optional(kind))
                }
            }
        }
    }

    private func sweepItemRow(_ item: SweepScanItem) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.displayName)
                    .font(.subheadline.weight(.semibold))
                HStack(spacing: PTLSpacing.xs) {
                    Text(verbatim: "\(item.setCode) · \(item.collectorNumber)")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    if item.isDuplicate {
                        Label(L10n.Deep.Sweep.duplicate, systemImage: "doc.on.doc")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(appTheme.palette.warning)
                    }
                    if item.isLowConfidence {
                        Label(
                            L10n.Deep.Sweep.lowConfidence,
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(appTheme.palette.warning)
                    }
                    if let page = item.pageNumber, let pocket = item.pocketIndex {
                        Text(L10n.Deep.Sweep.pagePocket(page: page, pocket: pocket))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(appTheme.palette.textSecondary)
                    } else if let page = item.pageNumber {
                        Text(L10n.Deep.Sweep.page(page))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
            }
            Spacer()
            Stepper(
                value: Binding(
                    get: { item.quantity },
                    set: { quantity in
                        Task {
                            await viewModel.setSweepItemQuantity(
                                itemID: item.id, quantity: quantity
                            )
                        }
                    }
                ),
                in: 0...999
            ) {
                Text(item.quantity, format: .number)
                    .font(.subheadline.monospacedDigit())
            }
            .fixedSize()
            Button {
                Task {
                    await viewModel.setSweepItemStatus(
                        itemID: item.id,
                        status: item.status == .confirmed ? .pending : .confirmed
                    )
                }
            } label: {
                Image(systemName: item.status == .confirmed
                    ? "checkmark.circle.fill" : "circle")
            }
            .accessibilityLabel(L10n.Deep.Sweep.confirm)
            Button(role: .destructive) {
                Task {
                    await viewModel.setSweepItemStatus(itemID: item.id, status: .rejected)
                }
            } label: {
                Image(systemName: "xmark.circle")
            }
            .accessibilityLabel(L10n.Deep.Sweep.reject)
        }
        .opacity(item.status == .rejected ? 0.45 : 1)
    }

    private var manualSearchSection: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Button {
                showsManualSearch.toggle()
            } label: {
                Label(L10n.CardScanner.manualTitle, systemImage: "keyboard")
            }
            if showsManualSearch || viewModel.showsManualFallback {
                HStack(spacing: PTLSpacing.sm) {
                    TextField(L10n.CardScanner.manualPlaceholder, text: Bindable(viewModel).manualText)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .onSubmit { Task { await viewModel.searchManually() } }
                    Button(L10n.CardScanner.manualSearch) {
                        Task { await viewModel.searchManually() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                if viewModel.hasSearchedManually, viewModel.manualMatches.isEmpty {
                    Text(L10n.CardScanner.manualNoResults)
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                ForEach(viewModel.manualMatches) { match in
                    Button {
                        Task { await viewModel.selectManualMatch(match) }
                    } label: {
                        HStack(spacing: PTLSpacing.sm) {
                            CardThumbnailImageView(card: match.card, bucket: .rowThumbnail)
                                .frame(width: 36)
                                .aspectRatio(0.716, contentMode: .fit)
                            matchSummary(match)
                            Spacer()
                        }
                        .padding(PTLSpacing.sm)
                        .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - Preview

private struct ScannerPreviewCardRepository: CardRepository {
    func cards() async throws -> [PokemonCard] { [TestPreviewFactory.card()] }
    func cards(set _: CardSet) async throws -> [PokemonCard] { [TestPreviewFactory.card()] }
    func card(id _: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard {
        TestPreviewFactory.card()
    }
    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        [TestPreviewFactory.card()]
    }
    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        [TestPreviewFactory.card()]
    }
    func cards(
        setAbbreviation _: String,
        collectorNumber _: String,
        language _: CardLanguage
    ) async throws -> [PokemonCard] {
        [TestPreviewFactory.card()]
    }
}

#Preview {
    CardScannerView(cardRepository: ScannerPreviewCardRepository())
}
