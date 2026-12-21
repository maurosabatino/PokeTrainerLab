import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

extension DeckDetailView {
    // MARK: - Workbench

    var builderHeader: some View {
        Section {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                formatAndStatus
                DeckCompositionStrip(deck: viewModel.deck)
                    .padding(.vertical, -PTLSpacing.xxs)
                HStack(spacing: PTLSpacing.xs) {
                    Button {
                        isToolsPresented = true
                    } label: {
                        Label(L10n.Decks.Builder.tools, systemImage: "slider.horizontal.3")
                            .font(PTLTypography.subheadlineSemibold)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(appTheme.palette.accentText)
                    .accessibilityIdentifier("decks.builder.tools")
                    Spacer(minLength: 0)
                    PTLLayoutToggle(layout: $layout, listLabel: L10n.Common.layoutList, gridLabel: L10n.Common.layoutGrid)
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier("decks.builder.layout")
                }
                if !viewModel.deck.cards.isEmpty {
                    sectionFilters
                }
            }
            .padding(.vertical, PTLSpacing.sm)
            .listRowInsets(EdgeInsets(top: 0, leading: PTLSpacing.screen, bottom: 0, trailing: PTLSpacing.screen))
            .listRowBackground(appTheme.palette.background)
            .listRowSeparator(.hidden)
        }
    }

    @ViewBuilder
    private var formatAndStatus: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.sm) { formatStatusLine }
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) { formatStatusLine }
        }
        if let message = viewModel.errorMessage {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.warning)
        }
        if hasLoadedDeck, let analysis = viewModel.gapAnalysis, viewModel.ownershipByVariantID != nil {
            LabeledContent(L10n.Decks.Detail.ownedCards) {
                Text(verbatim: "\(analysis.totalAvailable) / \(analysis.totalRequired)")
                    .monospacedDigit()
            }
            .font(PTLTypography.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    @ViewBuilder
    private var formatStatusLine: some View {
        Text(viewModel.format.displayName)
            .font(PTLTypography.subheadlineSemibold)
            .foregroundStyle(appTheme.palette.textPrimary)
            .fixedSize(horizontal: true, vertical: false)
        if hasLoadedDeck && !viewModel.isLoading {
            let count = viewModel.validationIssues.count
            Label(
                count == 0 ? L10n.Decks.Detail.validDeck : "\(L10n.Decks.Detail.validationSection) · \(count)",
                systemImage: count == 0 ? "checkmark.seal" : "exclamationmark.triangle"
            )
            .font(PTLTypography.captionSemibold)
            .foregroundStyle(count == 0 ? appTheme.palette.successText : appTheme.palette.warning)
            .fixedSize(horizontal: true, vertical: false)
        }
        if !viewModel.canEdit {
            Text(verbatim: "\(viewModel.deck.totalCardsCount) / 60")
                .font(PTLTypography.subheadlineSemibold.monospacedDigit())
                .foregroundStyle(appTheme.palette.accentText)
        }
    }

    private var sectionFilters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: PTLSpacing.sm) {
                sectionButton(nil)
                ForEach([DeckSection.pokemon, .trainer, .energy, .unknown], id: \.self) { section in
                    if viewModel.cardsBySection.contains(where: { $0.section == section }) {
                        sectionButton(section)
                    }
                }
                if viewModel.ownershipByVariantID != nil {
                    Button {
                        missingOnly.toggle()
                    } label: {
                        filterTitle(L10n.Decks.Builder.onlyMissing, isSelected: missingOnly)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(missingOnly ? .isSelected : [])
                    .accessibilityIdentifier("decks.builder.missingOnly")
                }
            }
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottom) { Divider().allowsHitTesting(false) }
    }

    private func sectionButton(_ section: DeckSection?) -> some View {
        Button {
            selectedSection = section
        } label: {
            filterTitle(section?.displayName ?? L10n.Common.all, isSelected: selectedSection == section)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selectedSection == section ? .isSelected : [])
        .accessibilityIdentifier("decks.builder.category.\(section?.rawValue ?? "all")")
    }

    private func filterTitle(_ title: String, isSelected: Bool) -> some View {
        Text(title)
            .font(isSelected ? PTLTypography.subheadlineSemibold : PTLTypography.subheadline)
            .foregroundStyle(isSelected ? appTheme.palette.accentText : appTheme.palette.textSecondary)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, PTLSpacing.xxs)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if isSelected { Capsule().fill(appTheme.palette.accent).frame(height: 2) }
            }
    }

    @ViewBuilder
    var addCardDock: some View {
        if viewModel.canEdit {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PTLSpacing.md) { dockTotal; addCardAction }
                VStack(alignment: .leading, spacing: PTLSpacing.xs) { dockTotal; addCardAction }
            }
            .padding(.horizontal, PTLSpacing.screen)
            .padding(.vertical, PTLSpacing.xs)
            .background(.bar)
        }
    }

    private var dockTotal: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(L10n.Decks.Detail.totalCards)
                .font(PTLTypography.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            Text(verbatim: "\(viewModel.deck.totalCardsCount) / 60")
                .font(PTLTypography.headline.monospacedDigit())
                .foregroundStyle(appTheme.palette.textPrimary)
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.Decks.Detail.totalCards)
        .accessibilityValue("\(viewModel.deck.totalCardsCount) / 60")
        .accessibilityIdentifier("decks.builder.total")
    }

    private var addCardAction: some View {
        Button {
            isAddCardPresented = true
        } label: {
            Label(L10n.Decks.Builder.addCard, systemImage: "plus")
                .foregroundStyle(appTheme.palette.onAccent)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .disabled(viewModel.isLoading)
        .accessibilityIdentifier("decks.detail.addCard")
    }
}

extension DeckDetailView {
    var toolsSheet: some View {
        NavigationStack {
            List {
                formatSection
                DeckValidationSection(
                    issues: viewModel.validationIssues,
                    format: viewModel.format,
                    isLoading: viewModel.isLoading
                )
                gapSection
                DeckCompetitionLink(deck: viewModel.deck, format: viewModel.format, logger: logger)
                if deckNoteRepository != nil {
                    Section {
                        Button { isNotePresented = true } label: {
                            Label(L10n.Decks.Notes.section, systemImage: "note.text")
                        }
                    }
                }
                DeckProbabilitySection(
                    options: viewModel.probabilityOptions,
                    selectedDeckLimitID: Bindable(viewModel).selectedProbabilityDeckLimitID,
                    goingFirst: Bindable(viewModel).probabilityGoingFirst,
                    breakdown: viewModel.selectedProbabilityBreakdown
                )
                DeckHandSimulatorSection(
                    simulation: viewModel.handSimulation,
                    onReshuffle: { viewModel.simulateHand() },
                    onDrawNext: { viewModel.drawNextCard() }
                )
            }
            .navigationTitle(L10n.Decks.Builder.tools)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $isNotePresented) {
                if let deckNoteRepository {
                    DeckNoteView(deckID: viewModel.deck.id, repository: deckNoteRepository, logger: logger)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) { isToolsPresented = false }
                }
            }
        }
    }
}
