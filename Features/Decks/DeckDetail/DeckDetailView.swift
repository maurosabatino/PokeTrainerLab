import SwiftUI
import PokeTrainerLabDomain

struct DeckDetailView: View {
    @State private var viewModel: DeckDetailViewModel
    @State private var showCopiedFeedback = false
    @State private var isAddCardPresented = false

    /// Called with the (possibly edited) deck when the detail disappears,
    /// so the deck list can refresh its row without reloading.
    private let onDeckChanged: ((Deck) -> Void)?

    init(
        deck: Deck,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        logger: AppLogger? = nil,
        onDeckChanged: ((Deck) -> Void)? = nil
    ) {
        self.onDeckChanged = onDeckChanged
        _viewModel = State(
            initialValue: DeckDetailViewModel(
                deck: deck,
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
                logger: logger
            )
        )
    }

    var body: some View {
        List {
            headerSection
            editMessageSection
            validationSection
            gapSection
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
            unresolvedSection
            emptyDeckSection
            cardSections
        }
        .navigationTitle(viewModel.deck.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if viewModel.canEdit {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isAddCardPresented = true
                    } label: {
                        Label(L10n.Decks.Builder.addCard, systemImage: "plus")
                    }
                    .disabled(viewModel.isLoading)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    exportDeck()
                } label: {
                    Label("Esporta", systemImage: "square.and.arrow.up")
                }
                .disabled(viewModel.isLoading)
            }
        }
        .sheet(isPresented: $isAddCardPresented) {
            DeckCardSearchSheet(viewModel: viewModel)
        }
        .task { await viewModel.load() }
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
                    .transition(.opacity.combined(with: .scale))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showCopiedFeedback)
    }

    // MARK: - Header

    private var headerSection: some View {
        Section {
            LabeledContent(L10n.Decks.Detail.totalCards) {
                Text(verbatim: "\(viewModel.deck.totalCardsCount)/60")
                    .foregroundStyle(
                        viewModel.deck.totalCardsCount == 60 ? Color.primary : Color.orange
                    )
            }
            LabeledContent(L10n.Decks.Detail.pokemon, value: "\(viewModel.deck.pokemonCount)")
            LabeledContent(L10n.Decks.Detail.trainer, value: "\(viewModel.deck.trainerCount)")
            LabeledContent(L10n.Decks.Detail.energy, value: "\(viewModel.deck.energyCount)")

            Picker("Formato", selection: Bindable(viewModel).format) {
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
                    .foregroundStyle(PTLColors.warning)
            }
        }
    }

    @ViewBuilder
    private var emptyDeckSection: some View {
        if viewModel.deck.cards.isEmpty, !viewModel.isLoading {
            Section {
                Text(L10n.Decks.Builder.emptyDeck)
                    .foregroundStyle(PTLColors.secondaryText)
            }
        }
    }

    // MARK: - Validation

    @ViewBuilder
    private var validationSection: some View {
        if !viewModel.isLoading {
            Section(L10n.Decks.Detail.validationSection) {
                if viewModel.isValid {
                    Label(L10n.Decks.Detail.validDeck, systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    ForEach(viewModel.validationIssues, id: \.self) { issue in
                        validationIssueRow(issue)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func validationIssueRow(_ issue: DeckValidationIssue) -> some View {
        switch issue {
        case let .invalidTotalCards(current, expected):
            Label(
                "\(current) carte invece di \(expected)",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(.red)

        case let .tooManyCopies(deckLimitID, quantity, maximum):
            Label(
                "\(deckLimitID): \(quantity) copie (max \(maximum))",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(.red)

        case let .tooManyAceSpec(quantity, maximum):
            Label(
                "ACE SPEC: \(quantity) copie (max \(maximum))",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(.red)

        case let .tooManyRadiant(quantity, maximum):
            Label(
                "Radiant: \(quantity) copie (max \(maximum))",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(.red)

        case let .unresolvedVariant(variantID):
            Label(
                "Variante non trovata: \(variantID)",
                systemImage: "questionmark.circle.fill"
            )
            .foregroundStyle(.orange)

        case let .illegalInFormat(cardName, regulationMark):
            let markText = regulationMark.map { " (\($0))" } ?? ""
            Label(
                "\(cardName): illegale in Standard\(markText)",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(.red)
        }
    }

    // MARK: - Gap

    @ViewBuilder
    private var gapSection: some View {
        if let analysis = viewModel.gapAnalysis, analysis.missingCount > 0, !viewModel.isLoading {
            Section {
                LabeledContent("Carte possedute") {
                    Text(verbatim: "\(analysis.totalOwned)/\(analysis.totalRequired)")
                        .foregroundStyle(.orange)
                }

                ForEach(viewModel.relevantGaps, id: \.deckLimitID) { gap in
                    gapRow(gap)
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
                Text(verbatim: "Hai \(gap.owned), ne servono \(gap.required)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(verbatim: "−\(gap.missing)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
        }
    }

    // MARK: - Unresolved

    @ViewBuilder
    private var unresolvedSection: some View {
        let unresolved = viewModel.deck.unresolvedImportLines
        if !unresolved.isEmpty {
            Section("Non risolte (\(unresolved.count))") {
                ForEach(unresolved, id: \.self) { line in
                    HStack {
                        Text(verbatim: "\(line.quantity)x")
                            .foregroundStyle(.secondary)
                            .frame(width: 28, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.name)
                            Text(verbatim: "\(line.setCode) \(line.collectorNumber)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }
        }
    }

    // MARK: - Card sections

    private var cardSections: some View {
        ForEach(viewModel.cardsBySection, id: \.section) { sectionEntry in
            Section(sectionEntry.section.displayName) {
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

    private func cardRow(_ deckCard: DeckCard) -> some View {
        HStack {
            Text(verbatim: "\(deckCard.quantity)x")
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.cardName(deckCard))
                Text(verbatim: "\(viewModel.setCode(deckCard)) \(viewModel.collectorNumber(deckCard))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                AlternativePrintingsView(
                    alternatives: viewModel.alternativePrintings(for: deckCard)
                )
            }
            Spacer()
            if viewModel.isIllegalInCurrentFormat(deckCard) {
                Text(L10n.Decks.Detail.illegal)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(PTLColors.overlayText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.red)
                    .clipShape(Capsule())
            }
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
        .foregroundStyle(PTLColors.accent)
    }

    // MARK: - Export

    private func exportDeck() {
        UIPasteboard.general.string = viewModel.exportText()
        showCopiedFeedback = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            showCopiedFeedback = false
        }
    }
}

// MARK: - Alternative printings

private struct AlternativePrintingsView: View {
    let alternatives: [OwnedAlternativePrinting]

    var body: some View {
        if !alternatives.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.Decks.Detail.alternativePrintingsHeader)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(PTLColors.success)
                ForEach(alternatives) { alternative in
                    Text(
                        L10n.Decks.Detail.alternativePrinting(
                            setAbbreviation: alternative.card.setAbbreviation,
                            collectorNumber: alternative.card.collectorNumber.full,
                            ownedCopies: alternative.ownedCopies
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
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
