import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

extension DeckDetailView {
    // MARK: - Workbench

    var builderHeader: some View {
        Section {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: PTLSpacing.sm) { titleAndCount }
                    VStack(alignment: .leading, spacing: PTLSpacing.xs) { titleAndCount }
                }
                DeckCompositionStrip(deck: viewModel.deck)
                    .padding(.vertical, -PTLSpacing.xxs)
                formatAndStatus
                HStack(spacing: PTLSpacing.sm) {
                    Button {
                        isToolsPresented = true
                    } label: {
                        Label(L10n.Decks.Builder.tools, systemImage: "slider.horizontal.3")
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("decks.builder.tools")
                    Spacer(minLength: 0)
                    PTLLayoutPicker(
                        layout: $layout, viewLabel: L10n.Common.view,
                        listLabel: L10n.Common.layoutList, gridLabel: L10n.Common.layoutGrid
                    )
                    .frame(minHeight: 44)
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

    private var titleAndCount: some View {
        Group {
            Text(viewModel.deck.name)
                .font(.title2.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: "\(viewModel.deck.totalCardsCount) / 60")
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(appTheme.palette.accentText)
                .fixedSize()
                .accessibilityLabel(L10n.Decks.Detail.totalCards)
                .accessibilityValue("\(viewModel.deck.totalCardsCount) / 60")
                .accessibilityHidden(viewModel.canEdit)
                .accessibilityIdentifier("decks.builder.headerTotal")
        }
    }

    @ViewBuilder
    private var formatAndStatus: some View {
        Text(viewModel.format.displayName)
            .font(.subheadline)
            .foregroundStyle(appTheme.palette.textSecondary)
        if let message = viewModel.errorMessage {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.warning)
        } else if hasLoadedDeck && !viewModel.isLoading {
            let count = viewModel.validationIssues.count
            Label(
                count == 0 ? L10n.Decks.Detail.validDeck : L10n.Home.validationIssues(count),
                systemImage: count == 0 ? "checkmark.seal" : "exclamationmark.triangle"
            )
            .font(.subheadline)
            .foregroundStyle(count == 0 ? appTheme.palette.successText : appTheme.palette.warning)
            if let analysis = viewModel.gapAnalysis, viewModel.ownershipByVariantID != nil {
                LabeledContent(L10n.Decks.Detail.ownedCards) {
                    Text(verbatim: "\(analysis.totalAvailable) / \(analysis.totalRequired)")
                        .monospacedDigit()
                }
                .font(.subheadline)
                .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }

    private var sectionFilters: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            ScrollView(.horizontal) {
                HStack(spacing: PTLSpacing.xs) {
                    sectionButton(nil)
                    ForEach([DeckSection.pokemon, .trainer, .energy, .unknown], id: \.self) { section in
                        if viewModel.cardsBySection.contains(where: { $0.section == section }) {
                            sectionButton(section)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            if viewModel.ownershipByVariantID != nil {
                Toggle(L10n.Decks.Builder.onlyMissing, isOn: $missingOnly)
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("decks.builder.missingOnly")
            }
        }
    }

    private func sectionButton(_ section: DeckSection?) -> some View {
        Button {
            selectedSection = section
        } label: {
            Text(section?.displayName ?? L10n.Common.all)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, PTLSpacing.sm)
                .frame(minHeight: 44)
                .background(
                    selectedSection == section ? appTheme.palette.accentSoft : appTheme.palette.surfaceMuted,
                    in: Capsule()
                )
                .foregroundStyle(
                    selectedSection == section ? appTheme.palette.accentText : appTheme.palette.textPrimary
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selectedSection == section ? .isSelected : [])
        .accessibilityIdentifier("decks.builder.category.\(section?.rawValue ?? "all")")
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
