import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

enum CardDetailRelatedDestination: Hashable {
    case illustrator(String)
    case pokemon(Int)
}

struct CardDetailView: View {
    @Environment(\.appTheme) var appTheme
    @Environment(\.userProfileRepository) private var userProfileRepository
    @Environment(\.cardPricingProvider) private var pricingProvider
    @Environment(\.cardTraderWorkspace) private var cardTraderWorkspace
    @Environment(\.marketplacePreferencesStore) private var marketplaceStore
    @Environment(\.banListRepository) private var banListRepository
    @Environment(\.deepCollectionRepository) var deepCollectionRepository
    @State var viewModel: CardDetailViewModel
    @State var browsePager: CardBrowsePager
    @State var browseIndex: Int?
    @State var browseTask: Task<Void, Never>?
    @State var isBrowsing = false
    @State var isFullscreenPresented = false
    @State var isSheetFullscreenPresented = false
    @State var lensRequest: CardLensSection?
    @State var activeSection: CardLensSection?
    @State private var queuedRelatedDestination: CardDetailRelatedDestination?
    @State private var relatedRoute: CardDetailRelatedDestination?
    @State var comparisonRequest: CardComparisonRequest?
    @State var lensDetent: PresentationDetent = .large
    @State var comparisonSelection: PokemonCard?
    @State private var cardTraderFallbackLanguageCode: String?
    @Environment(\.dynamicTypeSize) var dynamicTypeSize

    private let cardRepository: CardRepository
    let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    let logger: AppLogger?

    init(
        cardID: PokemonCard.ID,
        cardLanguage: CardLanguage,
        variants: [PokemonCard] = [],
        browseCards: [CardSummary] = [],
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.logger = logger
        let pager = CardBrowsePager(cards: browseCards, selectedID: cardID, language: cardLanguage)
        _browsePager = State(initialValue: pager)
        _browseIndex = State(initialValue: pager.initialIndex)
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
        .toolbar { lensToolbar }
        .task {
            viewModel.configure(deepRepository: deepCollectionRepository)
            if viewModel.card == nil {
                await viewModel.load(loadSupplementary: false)
            } else {
                await viewModel.refreshVisibleOwnership()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .userDataSyncDidApply).receive(on: DispatchQueue.main)) { _ in
            Task { await viewModel.refreshVisibleOwnership() }
        }
        .task(id: viewModel.card?.identity.variantID) {
            guard viewModel.card != nil else { return }
            async let supplemental: Void = viewModel.loadSelectedSupplementary()
            await loadPrices()
            await supplemental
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
        .onDisappear { browseTask?.cancel() }
        .fullScreenCover(isPresented: $isFullscreenPresented) { fullscreenArtwork }
        .navigationDestination(item: $relatedRoute) { destination in
            relatedDestination(destination)
        }
        .sheet(item: $lensRequest, onDismiss: finishLensDismissal, content: { initial in
            if let card = viewModel.card {
                lensSheet(card: card, initial: initial)
                    .presentationDetents([.medium, .large], selection: $lensDetent)
                    .presentationDragIndicator(.visible)
                    .fullScreenCover(isPresented: $isSheetFullscreenPresented) { fullscreenArtwork }
            }
        })
        .sheet(item: $comparisonRequest, onDismiss: { comparisonSelection = nil }, content: { initial in
            comparisonSheet(initial: initial.printing)
        })
    }

    /// The Info sheet owns its own temporary presentation, not the app's
    /// navigation path. Dismiss it first; onDismiss pushes the typed route
    /// onto the NavigationStack that already owns this card detail.
    func openRelated(_ destination: CardDetailRelatedDestination) {
        guard relatedRoute == nil, queuedRelatedDestination == nil else { return }
        if lensRequest != nil {
            queuedRelatedDestination = destination
            lensRequest = nil
        } else {
            relatedRoute = destination
        }
    }

    private func finishLensDismissal() {
        activeSection = nil
        guard let destination = queuedRelatedDestination else { return }
        queuedRelatedDestination = nil
        relatedRoute = destination
    }

    @ViewBuilder
    func relatedDestination(_ destination: CardDetailRelatedDestination) -> some View {
        switch destination {
        case let .illustrator(illustrator):
            SearchView(
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
                userProfileRepository: userProfileRepository,
                banListRepository: banListRepository,
                logger: logger,
                illustrator: illustrator
            )
        case let .pokemon(dexID):
            PokedexSpeciesLoaderView(
                dexID: dexID,
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
                preferredLanguage: userProfileRepository?.load().cardLanguage ?? viewModel.card?.language,
                logger: logger
            )
        }
    }

    func canBrowse(_ delta: Int) -> Bool {
        guard !isBrowsing, let browseIndex else { return false }
        return browsePager.adjacent(to: browseIndex, delta: delta) != nil
    }

    func browse(_ delta: Int) {
        guard canBrowse(delta), let browseIndex,
              let next = browsePager.adjacent(to: browseIndex, delta: delta) else { return }
        let entry = browsePager.entries[next]
        isBrowsing = true
        browseTask = Task { @MainActor in
            defer { isBrowsing = false; browseTask = nil }
            let candidate = CardDetailViewModel(
                cardID: entry.id, cardLanguage: entry.language,
                cardRepository: cardRepository, cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository, logger: logger
            )
            candidate.configure(deepRepository: deepCollectionRepository)
            await candidate.load(loadSupplementary: false)
            guard !Task.isCancelled, candidate.card != nil else { return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                viewModel = candidate
                self.browseIndex = next
            }
        }
    }

    var decksContent: some View {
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

    /// Reuse the already loaded market data. A failed/in-progress refresh
    /// must not leave the previous listing looking like the current price.
    var inlineMinimumListing: CardMarketOffer? {
        guard let card = viewModel.card else { return nil }
        let pricing = viewModel.isLoadingPricing || viewModel.pricingErrorMessage != nil ? nil : viewModel.pricing
        var outcome = viewModel.isLoadingCardTrader || viewModel.cardTraderErrorMessage != nil
            ? nil : viewModel.cardTraderOutcome
        if case let .quote(quote) = outcome {
            let language = marketplacePreferences.primaryLanguageCode ?? cardTraderFallbackLanguageCode
            if quote.condition != marketplacePreferences.minimumCondition.cardTraderCondition
                || quote.languageCode != language {
                outcome = nil
            }
        }
        return CardMarketSummary.minimumListing(
            for: card, variants: viewModel.variants, pricing: pricing,
            cardTraderOutcome: outcome, selection: marketplaceSelection
        )
    }

    func loadPrices(forceCardTraderRefresh: Bool = false) async {
        await viewModel.loadPricing(
            using: pricingProvider, selection: marketplaceSelection
        )
        guard !Task.isCancelled else { return }
        await loadCardTraderQuote(forceRefresh: forceCardTraderRefresh)
    }

    /// No CardTrader request at all while the marketplace is
    /// disabled for this card's catalog.
    private func loadCardTraderQuote(forceRefresh: Bool = false) async {
        guard marketplaceSelection.isCardTraderEnabled else { return }
        // Read persisted preferences once per quote request, never inside the view body.
        cardTraderFallbackLanguageCode = cardTraderWorkspace?.preferencesRepository.load().languageCode
        await viewModel.loadCardTraderQuote(
            workspace: cardTraderWorkspace,
            forceRefresh: forceRefresh,
            marketplacePreferences: marketplacePreferences
        )
    }

    /// Mercato presents verified physical finishes and history; the
    /// collection tab stays focused on owned copies, placements and ledger.
    var pricingContent: some View {
        CardMarketHeroView(
            pricing: viewModel.pricing,
            cardTraderOutcome: viewModel.cardTraderOutcome,
            isLoadingPricing: viewModel.isLoadingPricing,
            isLoadingCardTrader: viewModel.isLoadingCardTrader,
            history: viewModel.priceHistory,
            card: viewModel.card,
            variants: viewModel.variants,
            cardTraderMapping: viewModel.card.flatMap {
                cardTraderWorkspace?.mappingStore.mapping(forVariantID: $0.id)
            },
            marketplacePreferences: marketplacePreferences,
            catalog: marketplaceCatalog,
            pricingError: viewModel.pricingErrorMessage,
            cardTraderError: viewModel.cardTraderErrorMessage,
            cardTraderAvailable: cardTraderWorkspace != nil,
            fallbackLanguageCode: cardTraderFallbackLanguageCode,
            historyAvailable: deepCollectionRepository != nil,
            onRefresh: { await viewModel.loadPricing(using: pricingProvider, selection: marketplaceSelection) },
            onRefreshCardTrader: { await loadCardTraderQuote(forceRefresh: true) },
            onConfirmCardTrader: { candidate, reference in
                await viewModel.confirmCardTraderMapping(
                    candidate: candidate, reference: reference, workspace: cardTraderWorkspace,
                    marketplacePreferences: marketplacePreferences
                )
            }
        ) {
            if let card = viewModel.card {
                PriceWatchAddSection(card: card, logger: logger)
            }
        }
    }

    func sectionHeading(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(PTLTypography.headline)
            .foregroundStyle(appTheme.palette.accent)
    }

    // MARK: - Rules and statistics

    /// Bidirectional Pokédex entry: from this card to its species and all
    /// its printings. Cards whose source declares no dex number say so
    /// honestly instead of guessing the species from the name.
    @ViewBuilder
    func pokedexSection(card: PokemonCard) -> some View {
        let dexIDs = card.pokemonDetails?.dexIDs ?? []
        if !dexIDs.isEmpty {
            PTLCardContainer {
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    ForEach(dexIDs, id: \.self) { dexID in
                        Button {
                            openRelated(.pokemon(dexID))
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

extension CardDetailView {
    func statCell(label: String, flat: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(flat ? 0 : PTLSpacing.sm)
        .background(flat ? Color.clear : appTheme.palette.tint, in: RoundedRectangle(cornerRadius: PTLCornerRadius.sm))
    }

    @ViewBuilder
    func energyRow(types: [EnergyType]) -> some View {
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
    func weaknessContent(_ weakness: CardWeakness?) -> some View {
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
    func retreatContent(_ cost: Int?) -> some View {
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

    func movesCard(card: PokemonCard) -> some View {
        let rules = card.rules.filter { if case .ability = $0 { return true }; return false }
            + card.rules.filter { if case .ability = $0 { return false }; return true }
        return VStack(alignment: .leading, spacing: PTLSpacing.md) {
            ForEach(Array(rules.enumerated()), id: \.offset) { index, rule in
                if index > 0 { Divider() }
                CardRuleBlockView(rule: rule)
            }
        }
    }

    // MARK: - Printings

    var variantsContent: some View {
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
    var ownershipLanguageSelector: some View {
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
    func trackedLanguageChips(_ variant: PokemonCard) -> some View {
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
