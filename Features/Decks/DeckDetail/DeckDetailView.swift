import Foundation
import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct DeckDetailView: View {
    @Environment(\.appTheme) var appTheme
    @Environment(\.deckNoteRepository) var deckNoteRepository
    @Environment(\.cardTraderWorkspace) private var cardTraderWorkspace
    @Environment(\.leagueDayWorkspace) private var leagueDayWorkspace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @PTLStoredLayout("deckBuilder", default: .grid) var layout
    @State var selectedSection: DeckSection?
    @State var missingOnly = false
    @State private var selectedCard: PokemonCard?
    @State private var replacementSource: DeckCard?
    @State var isToolsPresented = false
    @State var isNotePresented = false
    @State var viewModel: DeckDetailViewModel
    @State private var showCopiedFeedback = false
    @State var isAddCardPresented = false
    @State var hasLoadedDeck = false

    /// Called with the (possibly edited) deck when the detail disappears,
    /// so the deck list can refresh its row without reloading.
    let logger: AppLogger?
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
        GeometryReader { geometry in
            List {
                builderHeader
                editMessageSection
                unresolvedSection
                emptyDeckSection
                cardSections(gridWidth: geometry.size.width)
            }
            .listStyle(.plain)
            .listSectionSpacing(.compact)
            .scrollContentBackground(.hidden)
        }
        .background(appTheme.palette.background)
        .navigationTitle(viewModel.isEditing ? L10n.Decks.Builder.editorTitle : viewModel.deck.name)
        .navigationBarBackButtonHidden(viewModel.isEditing)
        .toolbar(viewModel.isEditing ? .hidden : .visible, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.isEditing {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.Decks.Create.cancel) { viewModel.cancelEditing() }
                        .disabled(viewModel.isSavingEdit)
                        .accessibilityIdentifier("decks.builder.cancel")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.Decks.Builder.done) { Task { await viewModel.finishEditing() } }
                        .fontWeight(.semibold)
                        .disabled(viewModel.isSavingEdit)
                        .accessibilityIdentifier("decks.builder.finish")
                }
            } else {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if viewModel.canEdit {
                        Button(L10n.Decks.Builder.edit) { viewModel.beginEditing() }
                            .disabled(viewModel.isLoading || !hasLoadedDeck)
                            .accessibilityIdentifier("decks.builder.edit")
                    }
                    DeckExportMenu(
                        deck: viewModel.deck, cardsByVariantID: viewModel.cardsByVariantID,
                        list: viewModel.exportText(), gaps: viewModel.relevantGaps, logger: logger, onCopy: exportDeck
                    ).disabled(viewModel.isLoading)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { addCardDock }
        .navigationDestination(isPresented: $isAddCardPresented) {
            DeckCardSearchView(viewModel: viewModel)
        }
        .navigationDestination(item: $replacementSource) { source in
            DeckPrintingReplacementView(viewModel: viewModel, source: source)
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
        .onDisappear { onDeckChanged?(viewModel.committedDeck) }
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
    // MARK: - Header

    internal var formatSection: some View {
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
    internal var gapSection: some View {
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
    private func cardSections(gridWidth: CGFloat) -> some View {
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
                    gridRows(sectionEntry.cards, section: sectionEntry.section, width: gridWidth)
                } else {
                    ForEach(sectionEntry.cards) { deckCard in
                        cardRow(deckCard)
                            .swipeActions(edge: .trailing) {
                                if viewModel.isEditing {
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

    private func gridRows(_ cards: [DeckCard], section: DeckSection, width: CGFloat) -> some View {
        let minimum: CGFloat = textSize.isAccessibilitySize ? 146 : 103
        let available = max(0, width - 2 * PTLSpacing.screen)
        let count = max(1, Int((available + PTLSpacing.sm) / (minimum + PTLSpacing.sm)))
        let starts = Array(stride(from: 0, to: cards.count, by: count))
        let identifier = "decks.builder.grid.\(section.rawValue)"
        return ForEach(starts, id: \.self) { start in
            DeckBuilderGridRow(
                cards: Array(cards[start ..< min(start + count, cards.count)]),
                columnCount: count, viewModel: viewModel,
                replaceCard: { replacementSource = $0 }, openCard: { selectedCard = $0 }
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(start == 0 ? identifier : "\(identifier).\(start)")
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
            if viewModel.isEditing {
                Button { replacementSource = deckCard } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.Decks.Builder.replacePrinting)
                .accessibilityIdentifier("decks.builder.replace.\(deckCard.variantID)")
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

struct AlternativePrintingsView: View {
    @Environment(\.appTheme) var appTheme
    let alternatives: [OwnedAlternativePrinting]
    var showsHeading = true

    var body: some View {
        if !alternatives.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                if showsHeading {
                    Text(L10n.Decks.Detail.alternativePrintingsHeader)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(appTheme.palette.success)
                }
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
