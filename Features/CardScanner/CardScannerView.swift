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
    @State private var viewModel: CardScannerViewModel
    @State private var showsManualSearch = false

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        preferredLanguage: CardLanguage? = nil,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(
            initialValue: CardScannerViewModel(
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
                preferredLanguage: preferredLanguage,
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
                .task { await viewModel.prepare() }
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
                    .foregroundStyle(PTLColors.secondaryText)
                if let candidate = viewModel.candidateMatches.first {
                    candidateBanner(candidate)
                }
                if let successMessage = viewModel.successMessage {
                    Text(successMessage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appTheme.palette.successText)
                }
                manualSearchSection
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
                    .foregroundStyle(PTLColors.primaryText)
                Text(L10n.CardScanner.confirmDescription)
                    .font(.subheadline)
                    .foregroundStyle(PTLColors.secondaryText)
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
                Button {
                    Task { await viewModel.addSelectedToCollection() }
                } label: {
                    Label(L10n.CardScanner.addToCollection, systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isSaving || viewModel.selectedMatch == nil)
                deckSection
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
                .foregroundStyle(PTLColors.primaryText)
            if viewModel.decks.isEmpty {
                Text(L10n.CardScanner.noDecks)
                    .font(.subheadline)
                    .foregroundStyle(PTLColors.secondaryText)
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
                CardThumbnailImageView(card: match.card)
                    .frame(width: 44)
                    .aspectRatio(0.716, contentMode: .fit)
                matchSummary(match)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(PTLColors.accent(for: appTheme))
                        .accessibilityLabel(L10n.Common.Accessibility.selected)
                }
            }
            .padding(PTLSpacing.sm)
            .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(PTLColors.accent(for: appTheme), lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func matchSummary(_ match: ScannedCardMatch) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(match.card.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)
            Text(verbatim: "\(match.card.setAbbreviation) · \(match.card.collectorNumber.full)")
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
            Text(confidenceLabel(match.confidence))
                .font(.caption2)
                .foregroundStyle(PTLColors.secondaryText)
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
            }
            .padding(PTLSpacing.md)
        }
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
                        .foregroundStyle(PTLColors.secondaryText)
                }
                ForEach(viewModel.manualMatches) { match in
                    Button {
                        Task { await viewModel.selectManualMatch(match) }
                    } label: {
                        HStack(spacing: PTLSpacing.sm) {
                            CardThumbnailImageView(card: match.card)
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
