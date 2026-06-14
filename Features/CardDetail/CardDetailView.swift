import SwiftUI

struct CardDetailView: View {
    @State private var viewModel: CardDetailViewModel
    @State private var selectedTab: DetailTab = .info
    @State private var isFullscreenPresented = false

    enum DetailTab: String, CaseIterable {
        case info = "Info"
        case variants = "Varianti"
        case decks = "Mazzi"

        var displayName: String {
            switch self {
            case .info: L10n.CardDetail.Tab.info
            case .variants: L10n.CardDetail.Tab.variants
            case .decks: L10n.CardDetail.Tab.decks
            }
        }
    }

    init(
        cardID: PokemonCard.ID,
        variants: [PokemonCard] = [],
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(
            initialValue: CardDetailViewModel(
                cardID: cardID,
                variants: variants,
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                logger: logger
            )
        )
    }

    var body: some View {
        Group {
            if let card = viewModel.card {
                mainLayout(card: card)
            } else if let errorMessage = viewModel.errorMessage {
                ContentUnavailableView(
                    "Non riesco a caricare la carta",
                    systemImage: "wifi.exclamationmark",
                    description: Text(errorMessage)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView("Caricamento...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(PTLColors.groupedBackground)
        .navigationTitle(viewModel.card?.name ?? "Carta")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
        .sheet(isPresented: $isFullscreenPresented) {
            if let card = viewModel.card {
                CardDetailFullscreenSheet(card: card)
            }
        }
    }

    // MARK: - Main layout

    private func mainLayout(card: PokemonCard) -> some View {
        VStack(spacing: 0) {
            CardDetailHeroView(
                card: card,
                variants: viewModel.variants,
                copiesCount: viewModel.copiesCount(for:),
                variantTitle: viewModel.variantTitle(for:),
                onThumbnailTapped: { isFullscreenPresented = true }
            )
            .background(PTLColors.appBackground)

            Divider()

            Picker(L10n.CardDetail.sectionPickerLabel, selection: $selectedTab) {
                ForEach(DetailTab.allCases, id: \.self) { tab in
                    Text(tab.displayName).tag(tab)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .padding(.horizontal, PTLSpacing.md)
            .padding(.vertical, PTLSpacing.sm)
            .background(PTLColors.appBackground)

            Divider()

            ScrollView {
                VStack(spacing: PTLSpacing.md) {
                    switch selectedTab {
                    case .info:
                        infoTabContent(card: card)
                    case .variants:
                        variantsContent
                    case .decks:
                        decksPlaceholder
                    }
                }
                .padding(PTLSpacing.md)
            }
            .background(PTLColors.groupedBackground)
            .frame(maxHeight: .infinity)
        }
    }

    // MARK: - Info tab

    @ViewBuilder
    private func infoTabContent(card: PokemonCard) -> some View {
        if let details = card.pokemonDetails {
            statsCard(details: details)
        }
        if !card.rules.isEmpty {
            movesCard(card: card)
        }
    }

    private func statsCard(details: PokemonDetails) -> some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Label("Statistiche", systemImage: "chart.bar.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)

                LazyVGrid(
                    columns: [GridItem(.flexible()), GridItem(.flexible())],
                    spacing: PTLSpacing.sm
                ) {
                    statCell(label: "PS") {
                        Text(details.hp.map(String.init) ?? "—")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PTLColors.primaryText)
                    }
                    statCell(label: "Tipo") { energyRow(types: details.types) }
                    statCell(label: "Debolezza") { weaknessContent(details.weakness) }
                    statCell(label: "Ritirata") { retreatContent(details.retreatCost) }
                }
            }
        }
    }

    private func statCell(label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PTLSpacing.sm)
        .background(Color(.secondarySystemFill))
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
    }

    @ViewBuilder
    private func energyRow(types: [EnergyType]) -> some View {
        if types.isEmpty {
            Text("—")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)
        } else {
            HStack(spacing: 4) {
                ForEach(types, id: \.self) { EnergyCircle(type: $0, size: 20) }
            }
        }
    }

    @ViewBuilder
    private func weaknessContent(_ weakness: CardWeakness?) -> some View {
        if let weakness {
            HStack(spacing: 4) {
                ForEach(weakness.types, id: \.self) { EnergyCircle(type: $0, size: 20) }
                if let op = weakness.operatorSymbol, let amount = weakness.amount {
                    Text(verbatim: "\(op)\(amount)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PTLColors.primaryText)
                }
            }
        } else {
            Text("—")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)
        }
    }

    @ViewBuilder
    private func retreatContent(_ cost: Int?) -> some View {
        if let cost, cost > 0 {
            HStack(spacing: 2) {
                ForEach(0 ..< min(cost, 5), id: \.self) { _ in EnergyCircle(type: .colorless, size: 20) }
            }
        } else {
            Text("—")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PTLColors.primaryText)
        }
    }

    private func movesCard(card: PokemonCard) -> some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Label("Testo carta", systemImage: "doc.text.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)

                VStack(spacing: 0) {
                    ForEach(Array(card.rules.enumerated()), id: \.offset) { index, rule in
                        if index > 0 { Divider() }
                        CardRuleBlockView(rule: rule)
                    }
                }
            }
        }
    }

    // MARK: - Variants tab

    private var variantsContent: some View {
        PTLCardContainer {
            VStack(spacing: 0) {
                ForEach(Array(viewModel.variants.enumerated()), id: \.element.id) { index, variant in
                    if index > 0 { Divider().padding(.leading, 68) }
                    variantRow(variant)
                }
            }
        }
    }

    private func variantRow(_ variant: PokemonCard) -> some View {
        HStack(spacing: PTLSpacing.md) {
            CardThumbnailImageView(card: variant)
                .frame(width: 48, height: 67)

            CardOwnershipCounterRow(
                title: viewModel.variantTitle(for: variant),
                copiesCount: viewModel.copiesCount(for: variant),
                isUpdating: viewModel.isUpdatingOwnership,
                onDecrement: { Task { [weak viewModel] in await viewModel?.decrementOwnership(for: variant) } },
                onIncrement: { Task { [weak viewModel] in await viewModel?.incrementOwnership(for: variant) } }
            )
        }
        .padding(.vertical, PTLSpacing.xs)
    }

    // MARK: - Decks tab

    private var decksPlaceholder: some View {
        ContentUnavailableView(
            "Prossimamente",
            systemImage: "rectangle.stack.badge.play",
            description: Text(verbatim: "Vedrai qui i mazzi che contengono questa carta.")
        )
        .padding(.top, PTLSpacing.xl)
    }
}

#Preview("Light") {
    NavigationStack {
        CardDetailView(
            cardID: TestPreviewFactory.card().id,
            cardRepository: MockCardRepository(),
            cardOwnershipRepository: InMemoryCardOwnershipRepository()
        )
    }
}

#Preview("Dark") {
    NavigationStack {
        CardDetailView(
            cardID: TestPreviewFactory.card().id,
            cardRepository: MockCardRepository(),
            cardOwnershipRepository: InMemoryCardOwnershipRepository()
        )
    }
    .preferredColorScheme(.dark)
}
