import SwiftUI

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
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.75))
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
            LabeledContent("Carte totali") {
                Text(verbatim: "\(viewModel.deck.totalCardsCount)/60")
                    .foregroundStyle(
                        viewModel.deck.totalCardsCount == 60 ? Color.primary : Color.orange
                    )
            }
            LabeledContent("Pokémon", value: "\(viewModel.deck.pokemonCount)")
            LabeledContent("Trainer", value: "\(viewModel.deck.trainerCount)")
            LabeledContent("Energia", value: "\(viewModel.deck.energyCount)")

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
            Section("Validazione") {
                if viewModel.isValid {
                    Label("Mazzo valido", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    ForEach(
                        Array(viewModel.validationIssues.enumerated()),
                        id: \.offset
                    ) { _, issue in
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

                ForEach(analysis.gaps.filter { $0.missing > 0 }, id: \.deckLimitID) { gap in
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
                ForEach(Array(unresolved.enumerated()), id: \.offset) { _, line in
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
            }
            if viewModel.isIllegalInCurrentFormat(deckCard) {
                Spacer()
                Text(L10n.Decks.Detail.illegal)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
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

private extension DeckSection {
    var displayName: String {
        switch self {
        case .pokemon: "Pokémon"
        case .trainer: "Trainer"
        case .energy: "Energia"
        case .unknown: "Sconosciuto"
        }
    }
}
