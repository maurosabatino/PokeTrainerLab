import SwiftUI
import PokeTrainerLabDomain

struct DeckDetailView: View {
    @State private var viewModel: DeckDetailViewModel
    @State private var showCopiedFeedback = false

    init(
        deck: Deck,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(
            initialValue: DeckDetailViewModel(
                deck: deck,
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                logger: logger
            )
        )
    }

    var body: some View {
        List {
            headerSection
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
            cardSections
        }
        .navigationTitle(viewModel.deck.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    exportDeck()
                } label: {
                    Label("Esporta", systemImage: "square.and.arrow.up")
                }
                .disabled(viewModel.isLoading)
            }
        }
        .task { await viewModel.load() }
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
            if viewModel.isIllegalInCurrentFormat(deckCard) {
                Spacer()
                Text(L10n.Decks.Detail.illegal)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(PTLColors.overlayText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.red)
                    .clipShape(Capsule())
            }
        }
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
