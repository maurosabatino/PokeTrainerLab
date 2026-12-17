import PokeTrainerLabDomain
import SwiftUI

struct CardDetailView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.cardPricingProvider) private var pricingProvider
    @Environment(\.banListRepository) private var banListRepository
    @State private var viewModel: CardDetailViewModel
    @State private var selectedTab: DetailTab = .info
    @State private var isFullscreenPresented = false
    @State private var rulesExpanded = false
    @State private var pricesExpanded = false

    enum DetailTab: String, CaseIterable {
        case info = "Info"
        case variants = "Varianti"
        case decks = "Mazzi"
        case prices = "Prices"

        var displayName: String {
            switch self {
            case .info: L10n.CardDetail.Tab.info
            case .variants: L10n.CardDetail.Tab.variants
            case .decks: L10n.CardDetail.Tab.decks
            case .prices: L10n.CardDetail.pricesTitle
            }
        }
    }

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?

    init(
        cardID: PokemonCard.ID,
        cardLanguage: CardLanguage,
        variants: [PokemonCard] = [],
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.logger = logger
        _viewModel = State(
            initialValue: CardDetailViewModel(
                cardID: cardID,
                cardLanguage: cardLanguage,
                variants: variants,
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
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
                    L10n.CardDetail.loadError,
                    systemImage: "wifi.exclamationmark",
                    description: Text(errorMessage)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView(L10n.CardDetail.loading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(appTheme.palette.background)
        .navigationTitle(viewModel.card?.name ?? L10n.CardDetail.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.load()
            await viewModel.loadPricing(using: pricingProvider)
        }
        .sheet(isPresented: $isFullscreenPresented) {
            if let card = viewModel.card {
                CardDetailFullscreenSheet(card: card)
            }
        }
    }

    // MARK: - Main layout

    private func mainLayout(card: PokemonCard) -> some View {
        ScrollView {
            VStack(spacing: PTLSpacing.lg) {
                CardDetailHeroView(
                    card: card,
                    variants: viewModel.variants,
                    copiesCount: viewModel.copiesCount(for:),
                    variantTitle: viewModel.variantTitle(for:),
                    onThumbnailTapped: { isFullscreenPresented = true }
                )

                pokedexSection(card: card)

                if let error = viewModel.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(PTLColors.warning)
                }

                switch appTheme {
                case .studio:
                    studioContent(card: card)
                case .album:
                    albumContent(card: card)
                case .arena:
                    arenaContent(card: card)
                }
            }
            .padding(PTLSpacing.md)
            .padding(.bottom, PTLSpacing.lg)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .tint(appTheme.palette.accent)
        .refreshable { await viewModel.loadPricing(using: pricingProvider) }
    }

    private func studioContent(card: PokemonCard) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.lg) {
            sectionHeading(L10n.CardDetail.printings, icon: "square.stack.3d.up")
            variantsContent
            PTLCardContainer {
                DisclosureGroup(isExpanded: $rulesExpanded) {
                    infoTabContent(card: card).padding(.top, PTLSpacing.md)
                } label: {
                    Label(L10n.CardDetail.rules, systemImage: "text.alignleft")
                        .font(.headline)
                }
            }
            PTLCardContainer {
                DisclosureGroup(isExpanded: $pricesExpanded) {
                    pricingContent.padding(.top, PTLSpacing.md)
                } label: {
                    Label(L10n.CardDetail.pricesTitle, systemImage: "chart.line.uptrend.xyaxis")
                        .font(.headline)
                }
            }
            if viewModel.showsDeckUsage {
                sectionHeading(L10n.CardDetail.Tab.decks, icon: "square.stack.3d.up")
                decksContent
            }
        }
    }

    private func albumContent(card: PokemonCard) -> some View {
        VStack(spacing: PTLSpacing.md) {
            Picker(L10n.CardDetail.sectionPickerLabel, selection: $selectedTab) {
                ForEach(DetailTab.allCases, id: \.self) { tab in
                    Text(tab.displayName).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            switch selectedTab {
            case .info: infoTabContent(card: card)
            case .variants: variantsContent
            case .decks: decksContent
            case .prices: pricingContent
            }
        }
    }

    private func arenaContent(card: PokemonCard) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.lg) {
            sectionHeading(L10n.CardDetail.printings, icon: "square.stack.3d.up")
            variantsContent
            if !card.rules.isEmpty { movesCard(card: card) }
            if let details = card.pokemonDetails { statsCard(details: details) }
            sectionHeading(L10n.CardDetail.pricesTitle, icon: "chart.line.uptrend.xyaxis")
            pricingContent
            if viewModel.showsDeckUsage {
                sectionHeading(L10n.CardDetail.Tab.decks, icon: "square.stack.3d.up")
                decksContent
            }
        }
    }

    private var decksContent: some View {
        CardDeckUsageSection(usages: viewModel.deckUsages) { deck in
            DeckDetailView(
                deck: deck,
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                banListRepository: banListRepository,
                logger: logger
            )
        }
    }

    private var pricingContent: some View {
        CardPricingSection(
            pricing: viewModel.pricing,
            isLoading: viewModel.isLoadingPricing,
            errorMessage: viewModel.pricingErrorMessage,
            onRefresh: { await viewModel.loadPricing(using: pricingProvider) }
        )
    }

    private func sectionHeading(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(PTLTypography.headline)
            .foregroundStyle(appTheme.palette.accent)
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

    /// Bidirectional Pokédex entry: from this card to its species and all
    /// its printings. Cards whose source declares no dex number say so
    /// honestly instead of guessing the species from the name.
    @ViewBuilder
    private func pokedexSection(card: PokemonCard) -> some View {
        let dexIDs = card.pokemonDetails?.dexIDs ?? []
        if !dexIDs.isEmpty {
            PTLCardContainer {
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    ForEach(dexIDs, id: \.self) { dexID in
                        NavigationLink {
                            PokedexSpeciesLoaderView(
                                dexID: dexID,
                                cardRepository: cardRepository,
                                cardOwnershipRepository: cardOwnershipRepository,
                                deckRepository: deckRepository,
                                preferredLanguage: card.language,
                                logger: logger
                            )
                        } label: {
                            HStack(spacing: PTLSpacing.sm) {
                                Image(systemName: "book.closed")
                                    .foregroundStyle(appTheme.palette.accent)
                                Text(L10n.Pokedex.viewInPokedex)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(appTheme.palette.textPrimary)
                                Text(verbatim: L10n.Pokedex.dexNumberLabel(dexID))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(appTheme.palette.accentText)
                                    .padding(.horizontal, PTLSpacing.xs)
                                    .padding(.vertical, PTLSpacing.xxs)
                                    .background(appTheme.palette.accentSoft, in: Capsule())
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(appTheme.palette.textSecondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else if card.cardType == .pokemon {
            Label(L10n.Pokedex.dexNumberUnknown, systemImage: "book.closed")
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Card detail sections

private extension CardDetailView {
    private func statsCard(details: PokemonDetails) -> some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Label(L10n.CardDetail.statistics, systemImage: "chart.bar.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)

                LazyVGrid(
                    columns: [GridItem(.flexible()), GridItem(.flexible())],
                    spacing: PTLSpacing.sm
                ) {
                    statCell(label: L10n.CardDetail.hp) {
                        Text(details.hp.map(String.init) ?? "—")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PTLColors.primaryText)
                    }
                    statCell(label: L10n.CardDetail.type) { energyRow(types: details.types) }
                    statCell(label: L10n.CardDetail.weakness) { weaknessContent(details.weakness) }
                    statCell(label: L10n.CardDetail.retreat) { retreatContent(details.retreatCost) }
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
        .background(appTheme.palette.tint)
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
                Label(L10n.CardDetail.rules, systemImage: "doc.text.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)

                VStack(spacing: 0) {
                    ForEach(Array(card.rules.enumerated()), id: \.offset) { index, rule in
                        if index > 0 {
                            Divider()
                        }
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
                    if index > 0 {
                        Divider().padding(.leading, 68)
                    }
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
                onDecrement: { Task { [weak viewModel = viewModel] in await viewModel?.decrementOwnership(for: variant) } },
                onIncrement: { Task { [weak viewModel = viewModel] in await viewModel?.incrementOwnership(for: variant) } }
            )
        }
        .padding(.vertical, PTLSpacing.xs)
    }
}
