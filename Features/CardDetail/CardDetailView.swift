import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct CardDetailView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.cardPricingProvider) private var pricingProvider
    @Environment(\.cardTraderWorkspace) private var cardTraderWorkspace
    @Environment(\.marketplacePreferencesStore) private var marketplaceStore
    @Environment(\.banListRepository) private var banListRepository
    @Environment(\.deepCollectionRepository) private var deepCollectionRepository
    @State private var viewModel: CardDetailViewModel
    @State private var isFullscreenPresented = false
    @State private var rulesExpanded = false
    @State private var pricesExpanded = false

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
                PTLStateView(
                    PTLStateContent(kind: .error, title: L10n.CardDetail.loadError, message: errorMessage)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                PTLStateView(PTLStateContent(kind: .loading, title: L10n.CardDetail.loading))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(appTheme.palette.background)
        .navigationTitle(viewModel.card?.name ?? L10n.CardDetail.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            viewModel.configure(deepRepository: deepCollectionRepository)
            await viewModel.load()
            await loadPrices()
        }
        // Re-enabling CardTrader (or changing the condition/language
        // filters) in Settings > Prezzi while this detail exists
        // refreshes the quote; disabling only hides it, no request.
        .onChange(of: marketplaceSelection.isCardTraderEnabled) { _, enabled in
            if enabled {
                Task { await loadCardTraderQuote() }
            }
        }
        .onChange(of: marketplacePreferences.minimumCondition) { _, _ in
            if marketplaceSelection.isCardTraderEnabled {
                Task { await loadCardTraderQuote() }
            }
        }
        .onChange(of: marketplacePreferences.languageCodes) { _, _ in
            if marketplaceSelection.isCardTraderEnabled {
                Task { await loadCardTraderQuote() }
            }
        }
        .fullScreenCover(isPresented: $isFullscreenPresented) {
            if let card = viewModel.card {
                CardDetailFullscreenSheet(
                    card: card,
                    options: viewModel.variants.map { variant in
                        CardFullscreenVariantOption(card: variant, title: viewModel.variantTitle(for: variant))
                    }
                )
            }
        }
    }

    // MARK: - Main layout

    private func mainLayout(card: PokemonCard) -> some View {
        ScrollView {
            LazyVStack(spacing: PTLSpacing.lg) {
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
                        .foregroundStyle(appTheme.palette.warning)
                }

                // One Studio pulito structure for every theme: Album and
                // Arena differ only in palette and corner radius.
                unifiedContent(card: card)
            }
            .padding(PTLSpacing.md)
            .padding(.bottom, PTLSpacing.lg)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .tint(appTheme.palette.accent)
        .refreshable {
            await loadPrices(forceCardTraderRefresh: true)
        }
    }

    @ViewBuilder
    private func unifiedContent(card: PokemonCard) -> some View {
        sectionHeading(L10n.CardDetail.printings, icon: "square.stack.3d.up")
        variantsContent
        CardDeepCollectionSection(
            deepRepository: deepCollectionRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            variants: viewModel.variants,
            copiesCount: viewModel.copiesCount(for:),
            variantTitle: viewModel.variantTitle(for:),
            logger: logger
        )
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
            sectionHeading(L10n.CardDetail.Section.decks, icon: "square.stack.3d.up")
            decksContent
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

    private var marketplacePreferences: MarketplacePreferences {
        marketplaceStore?.preferences ?? .default
    }

    private var marketplaceCatalog: MarketplaceCatalog {
        MarketplaceCatalog(
            cardLanguage: viewModel.card?.language ?? .appDefault
        )
    }

    private var marketplaceSelection: MarketplaceCatalogSelection {
        marketplacePreferences.selection(for: marketplaceCatalog)
    }

    private func loadPrices(forceCardTraderRefresh: Bool = false) async {
        await viewModel.loadPricing(
            using: pricingProvider, selection: marketplaceSelection
        )
        await loadCardTraderQuote(forceRefresh: forceCardTraderRefresh)
    }

    /// No CardTrader request at all while the marketplace is
    /// disabled for this card's catalog.
    private func loadCardTraderQuote(forceRefresh: Bool = false) async {
        guard marketplaceSelection.isCardTraderEnabled else { return }
        await viewModel.loadCardTraderQuote(
            workspace: cardTraderWorkspace,
            forceRefresh: forceRefresh,
            marketplacePreferences: marketplacePreferences
        )
    }

    /// Slice E "Mercato" hero first (best price, source chips,
    /// sparkline, comparison, watch threshold integrated), then the
    /// per-source detail underneath. Marketplaces disabled for
    /// this card's catalog in Settings > Prezzi stay hidden in all
    /// of it.
    private var pricingContent: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            CardMarketHeroView(
                pricing: viewModel.pricing,
                cardTraderOutcome: viewModel.cardTraderOutcome,
                isLoadingPricing: viewModel.isLoadingPricing,
                isLoadingCardTrader: viewModel.isLoadingCardTrader,
                history: viewModel.priceHistory,
                cardName: viewModel.card?.name ?? "",
                marketplacePreferences: marketplacePreferences,
                catalog: marketplaceCatalog
            ) {
                if let card = viewModel.card {
                    PriceWatchAddSection(card: card, logger: logger)
                }
            }
            CardPricingSection(
                pricing: viewModel.pricing,
                isLoading: viewModel.isLoadingPricing,
                errorMessage: viewModel.pricingErrorMessage,
                selection: marketplaceSelection,
                onRefresh: {
                    await viewModel.loadPricing(
                        using: pricingProvider,
                        selection: marketplaceSelection
                    )
                }
            )
            if cardTraderWorkspace != nil,
               marketplaceSelection.isCardTraderEnabled {
                Divider()
                CardTraderQuoteView(
                    outcome: viewModel.cardTraderOutcome,
                    isLoading: viewModel.isLoadingCardTrader,
                    errorMessage: viewModel.cardTraderErrorMessage,
                    onRefresh: {
                        await loadCardTraderQuote(forceRefresh: true)
                    },
                    onConfirm: { candidate, reference in
                        await viewModel.confirmCardTraderMapping(
                            candidate: candidate, reference: reference,
                            workspace: cardTraderWorkspace,
                            marketplacePreferences: marketplacePreferences
                        )
                    }
                )
            }
        }
    }

    private func sectionHeading(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(PTLTypography.headline)
            .foregroundStyle(appTheme.palette.accent)
    }

    // MARK: - Rules and statistics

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
                    .foregroundStyle(appTheme.palette.textPrimary)

                LazyVGrid(
                    columns: [GridItem(.flexible()), GridItem(.flexible())],
                    spacing: PTLSpacing.sm
                ) {
                    statCell(label: L10n.CardDetail.hp) {
                        Text(details.hp.map(String.init) ?? "—")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(appTheme.palette.textPrimary)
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
                .foregroundStyle(appTheme.palette.textSecondary)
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
                .foregroundStyle(appTheme.palette.textPrimary)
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
                        .foregroundStyle(appTheme.palette.textPrimary)
                }
            }
        } else {
            Text("—")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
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
                .foregroundStyle(appTheme.palette.textPrimary)
        }
    }

    private func movesCard(card: PokemonCard) -> some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Label(L10n.CardDetail.rules, systemImage: "doc.text.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)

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

    // MARK: - Printings

    private var variantsContent: some View {
        PTLCardContainer {
            VStack(spacing: 0) {
                ownershipLanguageSelector
                Divider()
                ForEach(Array(viewModel.variants.enumerated()), id: \.element.id) { index, variant in
                    if index > 0 {
                        Divider().padding(.leading, 68)
                    }
                    variantRow(variant)
                }
            }
        }
    }

    /// Single flag selector for the whole printings section: shows
    /// the chosen copy language (catalog/Italian by default) and
    /// opens a menu with every other supported language. Tracked
    /// languages carry their total copy count in the menu.
    private var ownershipLanguageSelector: some View {
        HStack(spacing: PTLSpacing.sm) {
            Text(L10n.CardDetail.ownedLanguage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
            Spacer()
            Menu {
                ForEach(viewModel.supportedOwnershipLanguages, id: \.identifier) { language in
                    Button {
                        viewModel.selectOwnershipLanguage(language)
                    } label: {
                        Label {
                            Text(verbatim: languageMenuTitle(language))
                        } icon: {
                            if language == viewModel.selectedOwnershipLanguage {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: PTLSpacing.xs) {
                    Text(verbatim: viewModel.selectedOwnershipLanguage.flagEmoji)
                    Text(verbatim: viewModel.selectedOwnershipLanguage.shortCode)
                        .font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(appTheme.palette.textPrimary)
                .padding(.horizontal, PTLSpacing.sm)
                .padding(.vertical, PTLSpacing.xs)
                .background(appTheme.palette.tint, in: Capsule())
            }
            .accessibilityLabel(L10n.CardDetail.ownedLanguage)
            .accessibilityValue(Text(verbatim: viewModel.selectedOwnershipLanguage.localizedName))
        }
        .padding(.vertical, PTLSpacing.xs)
    }

    private func languageMenuTitle(_ language: CardLanguage) -> String {
        let trackedCopies = viewModel.variants.reduce(0) {
            $0 + viewModel.copiesCount(for: $1, language: language)
        }
        let name = "\(language.flagEmoji) \(language.localizedName) (\(language.shortCode))"
        return trackedCopies > 0 ? "\(name) · \(trackedCopies)" : name
    }

    private func variantRow(_ variant: PokemonCard) -> some View {
        let language = viewModel.selectedOwnershipLanguage
        return VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            HStack(spacing: PTLSpacing.md) {
                CardThumbnailImageView(card: variant, bucket: .rowThumbnail)
                    .frame(width: 48, height: 67)

                // Stepper edits only the selected language; copies
                // in other languages stay visible as chips below.
                CardOwnershipCounterRow(
                    title: viewModel.variantTitle(for: variant),
                    copiesCount: viewModel.copiesCount(for: variant, language: language),
                    isUpdating: viewModel.isUpdatingOwnership,
                    onDecrement: {
                        Task { await viewModel.decrementOwnership(for: variant, language: language) }
                    },
                    onIncrement: {
                        Task { await viewModel.incrementOwnership(for: variant, language: language) }
                    }
                )
            }
            trackedLanguageChips(variant)
        }
        .padding(.vertical, PTLSpacing.xs)
    }

    /// Flag + count for every language with recorded copies on this
    /// printing, so no tracked language disappears when the stepper
    /// is switched to another one. Tapping a chip selects it.
    @ViewBuilder
    private func trackedLanguageChips(_ variant: PokemonCard) -> some View {
        let tracked = viewModel.trackedLanguages(for: variant)
        if !tracked.isEmpty {
            HStack(spacing: PTLSpacing.xs) {
                ForEach(tracked, id: \.identifier) { language in
                    Button {
                        viewModel.selectOwnershipLanguage(language)
                    } label: {
                        Text(verbatim: "\(language.flagEmoji) \(viewModel.copiesCount(for: variant, language: language))")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(
                                language == viewModel.selectedOwnershipLanguage
                                    ? appTheme.palette.accentText
                                    : appTheme.palette.textSecondary
                            )
                            .padding(.horizontal, PTLSpacing.xs)
                            .padding(.vertical, 2)
                            .background(
                                language == viewModel.selectedOwnershipLanguage
                                    ? appTheme.palette.accentSoft
                                    : appTheme.palette.tint,
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: language.localizedName))
                    .accessibilityValue(
                        Text(viewModel.copiesCount(for: variant, language: language), format: .number)
                    )
                }
                Spacer()
            }
            .padding(.leading, 60)
        }
    }
}
