import Foundation
import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct DeckDetailView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.deckNoteRepository) private var deckNoteRepository
    @Environment(\.cardTraderWorkspace) private var cardTraderWorkspace
    @Environment(\.leagueDayWorkspace) private var leagueDayWorkspace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @PTLStoredLayout("deckBuilder", default: .grid) private var layout
    @State private var selectedSection: DeckSection?
    @State private var missingOnly = false
    @State private var selectedCard: PokemonCard?
    @State private var isToolsPresented = false
    @State private var isNotePresented = false
    @State private var viewModel: DeckDetailViewModel
    @State private var showCopiedFeedback = false
    @State private var isAddCardPresented = false
    @State private var hasLoadedDeck = false

    /// Called with the (possibly edited) deck when the detail disappears,
    /// so the deck list can refresh its row without reloading.
    private let logger: AppLogger?
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let onDeckChanged: ((Deck) -> Void)?

    init(
        deck: Deck,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        banListRepository: (any BanListRepository)? = nil,
        logger: AppLogger? = nil,
        onDeckChanged: ((Deck) -> Void)? = nil
    ) {
        self.logger = logger
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.onDeckChanged = onDeckChanged
        _viewModel = State(
            initialValue: DeckDetailViewModel(
                deck: deck,
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
                banListRepository: banListRepository,
                logger: logger
            )
        )
    }

    var body: some View {
        List {
            builderHeader
            editMessageSection
            unresolvedSection
            emptyDeckSection
            cardSections
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(appTheme.palette.background)
        .navigationTitle(viewModel.deck.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                DeckExportMenu(
                    deck: viewModel.deck, cardsByVariantID: viewModel.cardsByVariantID,
                    list: viewModel.exportText(),
                    gaps: viewModel.relevantGaps, logger: logger, onCopy: exportDeck
                )
                .disabled(viewModel.isLoading)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { addCardDock }
        .sheet(isPresented: $isAddCardPresented) {
            DeckCardSearchSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $isToolsPresented) {
            toolsSheet
        }
        .navigationDestination(item: $selectedCard) { card in
            CardDetailView(
                cardID: card.id, cardLanguage: card.language,
                cardRepository: cardRepository, cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository, logger: logger
            )
        }
        .task {
            // Loan-aware gap analysis (v1.3): a failed loan load reads
            // as no loans rather than blocking the deck screen.
            let loans = (try? await leagueDayWorkspace?.repository.outstandingLoans()) ?? []
            await viewModel.load(loans: loans)
            if !Task.isCancelled { hasLoadedDeck = true }
        }
        .onChange(of: viewModel.deck.cards) { _, _ in
            if let selectedSection, !viewModel.deck.cards.contains(where: { $0.section == selectedSection }) {
                self.selectedSection = nil
            }
        }
        .onDisappear { onDeckChanged?(viewModel.deck) }
        .overlay {
            if viewModel.isLoading {
                ProgressView()
            }
        }
        .overlay(alignment: .bottom) {
            if showCopiedFeedback {
                Text(L10n.Decks.Detail.copied)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.overlayText)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(PTLColors.overlayScrim)
                    .clipShape(Capsule())
                    .padding(.bottom, 32)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: showCopiedFeedback)
        .sensoryFeedback(.success, trigger: showCopiedFeedback)
    }

}

private extension DeckDetailView {
    // MARK: - Workbench

    private var builderHeader: some View {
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
                .accessibilityIdentifier("decks.builder.total")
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
    private var addCardDock: some View {
        if viewModel.canEdit {
            Button {
                isAddCardPresented = true
            } label: {
                Label(L10n.Decks.Builder.addCard, systemImage: "plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isLoading)
            .padding(.horizontal, PTLSpacing.screen)
            .padding(.vertical, PTLSpacing.xs)
            .background(.bar)
            .accessibilityIdentifier("decks.detail.addCard")
        }
    }
}

private extension DeckDetailView {
    private var toolsSheet: some View {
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

    // MARK: - Header

    private var formatSection: some View {
        Section {
            Picker(L10n.Decks.Detail.format, selection: Bindable(viewModel).format) {
                ForEach(DeckFormat.allCases, id: \.self) { format in
                    Text(format.displayName).tag(format)
                }
            }
        }
    }

    // MARK: - Editing feedback

    @ViewBuilder
    private var editMessageSection: some View {
        if let editMessage = viewModel.editMessage {
            Section {
                Label(editMessage, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(appTheme.palette.warning)
            }
        }
    }

    @ViewBuilder
    private var emptyDeckSection: some View {
        if viewModel.deck.cards.isEmpty, !viewModel.isLoading {
            Section {
                Text(L10n.Decks.Builder.emptyDeck)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }

    // MARK: - Gap

    @ViewBuilder
    private var gapSection: some View {
        if let analysis = viewModel.gapAnalysis, analysis.missingCount > 0, !viewModel.isLoading {
            Section {
                LabeledContent(L10n.Decks.Detail.ownedCards) {
                    Text(verbatim: "\(analysis.totalAvailable)/\(analysis.totalRequired)")
                        .foregroundStyle(appTheme.palette.warning)
                }

                ForEach(viewModel.relevantGaps, id: \.deckLimitID) { gap in
                    gapRow(gap)
                }
                if cardTraderWorkspace != nil {
                    CardTraderDeckCostView(
                        outcome: viewModel.cardTraderCostOutcome,
                        isLoading: viewModel.isCalculatingCardTraderCost,
                        errorMessage: viewModel.cardTraderCostErrorMessage,
                        onCalculate: {
                            await viewModel.calculateCardTraderCost(
                                workspace: cardTraderWorkspace
                            )
                        }
                    )
                }
            } header: {
                Text(L10n.Decks.Detail.missingCardsHeader)
            }
        }
    }

    private func gapRow(_ gap: CardGap) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(gap.name)
                Text(L10n.Decks.Detail.ownedRequired(owned: gap.owned, required: gap.required))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                if gap.lentOut > 0 || gap.borrowedIn > 0 {
                    Text(verbatim: loanLine(gap))
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.warning)
                }
            }
            Spacer()
            Text(verbatim: "−\(gap.missing)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.warning)
        }
    }

    private func loanLine(_ gap: CardGap) -> String {
        var parts: [String] = []
        if gap.lentOut > 0 {
            parts.append("\(L10n.LeagueDay.lentOut): \(gap.lentOut)")
        }
        if gap.borrowedIn > 0 {
            parts.append("\(L10n.LeagueDay.borrowedIn): \(gap.borrowedIn)")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Unresolved

    @ViewBuilder
    private var unresolvedSection: some View {
        let unresolved = viewModel.deck.unresolvedImportLines
        if !unresolved.isEmpty {
            Section(L10n.Decks.Detail.unresolved(unresolved.count)) {
                ForEach(unresolved, id: \.self) { line in
                    HStack {
                        Text(verbatim: "\(line.quantity)x")
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .frame(width: 28, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.name)
                            Text(verbatim: "\(line.setCode) \(line.collectorNumber)")
                                .font(.caption)
                                .foregroundStyle(appTheme.palette.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(appTheme.palette.warning)
                    }
                }
            }
        }
    }

}

private extension DeckDetailView {
    // MARK: - Card sections

    @ViewBuilder
    private var cardSections: some View {
        let sections = viewModel.cardsBySection.filter { selectedSection == nil || $0.section == selectedSection }
        let visible = sections.compactMap { section, cards -> (section: DeckSection, cards: [DeckCard])? in
            let filtered = missingOnly ? cards.filter { viewModel.missingDeckLimitIDs.contains($0.deckLimitID) } : cards
            return filtered.isEmpty ? nil : (section: section, cards: filtered)
        }
        if visible.isEmpty && !viewModel.deck.cards.isEmpty && !viewModel.isLoading {
            PTLStateView(PTLStateContent(kind: .noResults, title: L10n.Common.noResultsTitle))
        }
        ForEach(visible, id: \.section) { sectionEntry in
            Section(sectionEntry.section.displayName) {
                if layout == .grid {
                    DeckBuilderGrid(cards: sectionEntry.cards, viewModel: viewModel) { selectedCard = $0 }
                        .accessibilityIdentifier("decks.builder.grid.\(sectionEntry.section.rawValue)")
                } else {
                    ForEach(sectionEntry.cards) { deckCard in
                        cardRow(deckCard)
                            .swipeActions(edge: .trailing) {
                                if viewModel.canEdit {
                                    Button(role: .destructive) {
                                        Task { await viewModel.removeCard(deckCard) }
                                    } label: {
                                        Label(L10n.Decks.Builder.removeCard, systemImage: "trash")
                                    }
                                }
                            }
                    }
                }
            }
        }
    }

    private func cardRow(_ deckCard: DeckCard) -> some View {
        HStack {
            Text(verbatim: "\(deckCard.quantity)x")
                .foregroundStyle(appTheme.palette.textSecondary)
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.cardName(deckCard))
                Text(verbatim: "\(viewModel.setCode(deckCard)) \(viewModel.collectorNumber(deckCard))")
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                AlternativePrintingsView(
                    alternatives: viewModel.alternativePrintings(for: deckCard)
                )
            }
            Spacer()
            DeckCardLegalityBadge(
                isIllegal: viewModel.isIllegalInCurrentFormat(deckCard),
                rotationRisk: viewModel.rotationWarningIDs.contains(deckCard.variantID)
            )
            if viewModel.canEdit {
                quantityStepper(deckCard)
            }
        }
    }

    /// Inline quantity editing: minus at 1 removes the row, plus is
    /// disabled at the copy limit (summed by `deckLimitID`).
    private func quantityStepper(_ deckCard: DeckCard) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            Button {
                Task { await viewModel.decrement(deckCard) }
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isSavingEdit)
            .accessibilityLabel(L10n.Decks.Builder.decreaseQuantity)

            Button {
                Task { await viewModel.increment(deckCard) }
            } label: {
                Image(systemName: "plus.circle")
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isSavingEdit || !viewModel.canIncrement(deckCard))
            .accessibilityLabel(L10n.Decks.Builder.increaseQuantity)
        }
        .foregroundStyle(appTheme.palette.accent)
    }

    // MARK: - Export

    private func exportDeck(format: DeckExportFormat) {
        UIPasteboard.general.string = viewModel.exportText(format: format)
        showCopiedFeedback = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            showCopiedFeedback = false
        }
    }
}

// MARK: - Alternative printings

private struct AlternativePrintingsView: View {
    @Environment(\.appTheme) private var appTheme
    let alternatives: [OwnedAlternativePrinting]

    var body: some View {
        if !alternatives.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.Decks.Detail.alternativePrintingsHeader)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(appTheme.palette.success)
                ForEach(alternatives) { alternative in
                    Text(
                        L10n.Decks.Detail.alternativePrinting(
                            setAbbreviation: alternative.card.setAbbreviation,
                            collectorNumber: alternative.card.collectorNumber.full,
                            ownedCopies: alternative.ownedCopies
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            .padding(.top, 2)
        }
    }
}

#Preview {
    List {
        AlternativePrintingsView(
            alternatives: [
                OwnedAlternativePrinting(card: TestPreviewFactory.card(), ownedCopies: 3)
            ]
        )
    }
}

// MARK: - Preview

private struct PreviewCardRepository: CardRepository {
    func cards() async throws -> [PokemonCard] {
        [TestPreviewFactory.card()]
    }

    func cards(set _: CardSet) async throws -> [PokemonCard] {
        [TestPreviewFactory.card()]
    }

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

private actor PreviewDeckRepository: DeckRepository {
    func decks() async throws -> [Deck] { [] }
    func deck(id _: Deck.ID) async throws -> Deck? { nil }
    func save(_: Deck) async throws {}
    func delete(id _: Deck.ID) async throws {}
}

private func previewDeck() -> Deck {
    let card = TestPreviewFactory.card()
    return Deck(
        name: "Preview Deck",
        cards: [
            DeckCard(
                variantID: card.id,
                functionalCardID: card.identity.functionalCardID,
                deckLimitID: card.identity.deckLimitID,
                section: .pokemon,
                quantity: 2
            )
        ]
    )
}

#Preview {
    NavigationStack {
        DeckDetailView(
            deck: previewDeck(),
            cardRepository: PreviewCardRepository(),
            deckRepository: PreviewDeckRepository()
        )
    }
}
