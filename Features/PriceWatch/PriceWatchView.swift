import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Price watchlist: one dedicated card per watched printing (artwork,
/// name/set, Zero and cached price, threshold, below-threshold state),
/// in a list or a three-column mosaic with the same content and
/// normalized heights. Tapping a card opens the card detail; every
/// secondary action (edit threshold, confirm the CardTrader printing,
/// marketplace search, remove) lives in the overflow menu and the
/// context menu. First load is a shimmer skeleton shaped like the
/// cards; a refresh keeps the loaded cards on screen.
struct PriceWatchView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.marketplacePreferencesStore) private var marketplaceStore
    @PTLStoredLayout("priceWatch") private var layout
    @State private var viewModel: PriceWatchViewModel
    @State private var thresholdItem: PriceWatchItem?
    @State private var confirmationItem: PriceWatchItem?
    @State private var presentedLink: MarketplaceLinkItem?

    private let cardRepository: CardRepository?
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?

    init(
        repository: PriceWatchRepository,
        cardRepository: CardRepository? = nil,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        pricingProvider: (any CardPricingProvider)? = nil,
        cardTraderWorkspace: CardTraderWorkspace? = nil,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.logger = logger
        _viewModel = State(initialValue: PriceWatchViewModel(
            repository: repository, cardRepository: cardRepository,
            pricingProvider: pricingProvider,
            cardTraderWorkspace: cardTraderWorkspace, logger: logger
        ))
    }

    private var marketplacePreferences: MarketplacePreferences {
        marketplaceStore?.preferences ?? .default
    }

    var body: some View {
        // One scroll view and one lazy grid for both presentations, the
        // Collection/Decks pattern: toggling list/mosaic only changes
        // the columns and the card layout, so scroll position and cell
        // identity survive (performance audit 2026-12-19).
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PTLSpacing.md) {
                if viewModel.isLoading {
                    PriceWatchSkeletonView(layout: layout)
                } else {
                    controlsCard
                    if let cardTraderError = viewModel.cardTraderErrorMessage {
                        errorBanner(cardTraderError, systemImage: "storefront")
                    }
                    if let errorMessage = viewModel.errorMessage {
                        errorBanner(
                            errorMessage,
                            systemImage: "exclamationmark.triangle"
                        )
                    }
                    if viewModel.items.isEmpty {
                        PTLStateView(PTLStateContent(
                            kind: .empty, title: L10n.PriceWatch.title,
                            message: L10n.PriceWatch.empty, systemImage: "tag"
                        ))
                        .frame(maxWidth: .infinity)
                    } else {
                        LazyVGrid(
                            columns: layout == .grid
                                ? PTLCollectionLayout.gridColumns
                                : [GridItem(.flexible())],
                            spacing: layout == .grid
                                ? PTLSpacing.sm : PTLSpacing.md
                        ) {
                            ForEach(viewModel.items) { item in
                                itemCell(item)
                            }
                        }
                    }
                }
            }
            .padding(PTLSpacing.md)
        }
        .background(appTheme.palette.background)
        .navigationTitle(L10n.PriceWatch.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PTLLayoutToggle(
                    layout: $layout,
                    listLabel: L10n.Common.layoutList,
                    gridLabel: L10n.Common.layoutGrid
                )
            }
        }
        .sheet(item: $thresholdItem) { thresholdSheet($0) }
        .sheet(item: $confirmationItem) { confirmationSheet($0) }
        .sheet(item: $presentedLink) { link in
            MarketplaceSafariView(url: link.url)
                .ignoresSafeArea()
        }
        .onChange(of: marketplacePreferences) { _, preferences in
            viewModel.updateMarketplacePreferences(preferences)
        }
        .onChange(of: viewModel.items.map(\.variantID)) { _, variantIDs in
            if let thresholdItem, !variantIDs.contains(thresholdItem.variantID) {
                self.thresholdItem = nil
            }
            if let confirmationItem,
               !variantIDs.contains(confirmationItem.variantID) {
                self.confirmationItem = nil
            }
        }
        .task {
            viewModel.updateMarketplacePreferences(marketplacePreferences)
            await viewModel.load()
        }
    }

    private func thresholdSheet(_ item: PriceWatchItem) -> some View {
        NavigationStack {
            PriceWatchThresholdEditorView(viewModel: viewModel, item: item) {
                thresholdItem = nil
            }
            .navigationTitle(item.cardName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.close) { thresholdItem = nil }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func confirmationSheet(_ item: PriceWatchItem) -> some View {
        NavigationStack {
            ScrollView {
                CardTraderQuoteView(
                    outcome: viewModel.cardTraderOutcomes[item.variantID],
                    isLoading: false,
                    errorMessage: viewModel.cardTraderErrorMessage,
                    onRefresh: {},
                    onConfirm: { candidate, reference in
                        await viewModel.confirmCardTraderMapping(
                            candidate: candidate, reference: reference
                        )
                    }
                )
                .padding(PTLSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(appTheme.palette.background)
            .navigationTitle(item.cardName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) { confirmationItem = nil }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Controls

    /// Notification toggle, explicit price refresh and the scope note:
    /// prices are only checked on refresh, never in the background.
    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Toggle(L10n.PriceWatch.notifications, isOn: notificationsBinding)
            Text(L10n.PriceWatch.notificationsHint)
                .font(.footnote)
                .foregroundStyle(appTheme.palette.textSecondary)
            Divider()
            Button {
                Task { await viewModel.refreshPrices() }
            } label: {
                if viewModel.isRefreshing {
                    HStack(spacing: PTLSpacing.xs) {
                        ProgressView().scaleEffect(0.8)
                        Text(L10n.PriceWatch.refresh)
                    }
                } else {
                    Label(L10n.PriceWatch.refresh, systemImage: "arrow.clockwise")
                }
            }
            .disabled(viewModel.isRefreshing || viewModel.items.isEmpty)
            Text(L10n.PriceWatch.scope)
                .font(.footnote)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            appTheme.palette.surface,
            in: RoundedRectangle(cornerRadius: appTheme.cornerRadius)
        )
    }

    private func errorBanner(_ message: String, systemImage: String) -> some View {
        Label(message, systemImage: systemImage)
            .foregroundStyle(appTheme.palette.warning)
            .padding(PTLSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                appTheme.palette.surface,
                in: RoundedRectangle(cornerRadius: appTheme.cornerRadius)
            )
    }

    // MARK: - Watch card cell

    /// Tap opens the card detail; the overflow menu overlays the card
    /// as a sibling of the link, so menu taps never navigate. When the
    /// exact printing is not in the catalog (no summary, or no card
    /// repository injected) the tap falls back to threshold editing
    /// instead of a detail that cannot load.
    private func itemCell(_ item: PriceWatchItem) -> some View {
        ZStack(alignment: .topTrailing) {
            tapTarget(item)
            PriceWatchCardOverflowMenu(
                item: item,
                showsConfirmPrinting: viewModel.cardTraderNeedsConfirmation(item),
                marketplacePreferences: marketplacePreferences,
                onEditThreshold: { thresholdItem = item },
                onConfirmPrinting: { confirmationItem = item },
                onRemove: { Task { await viewModel.remove(item) } },
                onOpenMarketplaceLink: { presentedLink = $0 }
            )
            .padding(PTLSpacing.xxs)
        }
        .contextMenu {
            PriceWatchCardMenuContent(
                item: item,
                showsConfirmPrinting: viewModel.cardTraderNeedsConfirmation(item),
                marketplacePreferences: marketplacePreferences,
                onEditThreshold: { thresholdItem = item },
                onConfirmPrinting: { confirmationItem = item },
                onRemove: { Task { await viewModel.remove(item) } },
                onOpenMarketplaceLink: { presentedLink = $0 }
            )
        }
    }

    @ViewBuilder
    private func tapTarget(_ item: PriceWatchItem) -> some View {
        if let cardRepository, viewModel.summary(for: item) != nil {
            NavigationLink {
                CardDetailView(
                    cardID: item.variantID,
                    cardLanguage: item.language,
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    logger: logger
                )
            } label: {
                watchCard(item)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("prices.watch.card.\(item.variantID)")
        } else {
            Button {
                thresholdItem = item
            } label: {
                watchCard(item)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("prices.watch.card.\(item.variantID)")
        }
    }

    private func watchCard(_ item: PriceWatchItem) -> some View {
        PriceWatchCardView(
            item: item,
            summary: viewModel.summary(for: item),
            cachedPriceEUR: viewModel.cachedPriceEUR(for: item),
            cardTraderState: viewModel.cardTraderState(for: item),
            isBelowThreshold: viewModel.isBelowThreshold(item)
                || viewModel.isCardTraderBelowThreshold(item),
            layout: layout,
            selection: viewModel.selection(for: item)
        )
    }

    private var notificationsBinding: Binding<Bool> {
        Binding(
            get: { viewModel.notificationsEnabled },
            set: { enabled in Task { await viewModel.setNotificationsEnabled(enabled) } }
        )
    }
}

/// Threshold editor reached from the card overflow menu (and as the
/// tap fallback when the printing is not in the catalog). Saving goes
/// through the view model, which resets the notification guards so a
/// new threshold can alert again.
struct PriceWatchThresholdEditorView: View {
    @Environment(\.appTheme) private var appTheme
    let viewModel: PriceWatchViewModel
    let item: PriceWatchItem
    let onDone: () -> Void

    @State private var thresholdText: String
    @State private var errorMessage: String?
    @FocusState private var isThresholdFocused: Bool

    init(
        viewModel: PriceWatchViewModel, item: PriceWatchItem,
        onDone: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.item = item
        self.onDone = onDone
        _thresholdText = State(initialValue: item.thresholdEUR
            .formatted(.number.precision(.fractionLength(0...2)))
            .replacingOccurrences(of: ",", with: "."))
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text(L10n.PriceWatch.threshold)
                    Spacer()
                    TextField(L10n.PriceWatch.threshold, text: $thresholdText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($isThresholdFocused)
                        .frame(maxWidth: 120)
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.warning)
                }
            } footer: {
                Text(verbatim: "\(item.setCode.uppercased()) · \(item.collectorNumber)")
            }
            Section {
                Button(L10n.PriceWatch.updateThreshold) { save() }
                    .disabled(thresholdText.isEmpty)
            }
        }
        .task { isThresholdFocused = true }
    }

    private func save() {
        let normalized = thresholdText
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value > 0 else {
            errorMessage = L10n.PriceWatch.invalidThreshold
            return
        }
        errorMessage = nil
        Task {
            await viewModel.updateThreshold(value, for: item)
            onDone()
        }
    }
}

/// Add-to-watchlist control for Card Detail's pricing section.
struct PriceWatchAddSection: View {
    @Environment(\.priceWatchRepository) private var repository
    @Environment(\.appTheme) private var appTheme
    @State private var thresholdText = ""
    @State private var existingWatch: PriceWatchItem?
    @State private var saved = false
    @State private var errorMessage: String?

    let card: PokemonCard
    let logger: AppLogger?

    var body: some View {
        if let repository {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                if let existingWatch {
                    Label(
                        L10n.PriceWatch.existing(threshold: existingWatch
                            .thresholdEUR.formatted(.currency(code: "EUR"))),
                        systemImage: "bell.fill"
                    )
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(appTheme.palette.successText)
                }
                HStack {
                    TextField(L10n.PriceWatch.threshold, text: $thresholdText)
                        .keyboardType(.decimalPad)
                    Button(existingWatch == nil
                        ? L10n.PriceWatch.setThreshold
                        : L10n.PriceWatch.updateThreshold) {
                        Task { await save(repository: repository) }
                    }
                    .disabled(thresholdText.isEmpty)
                    if existingWatch != nil {
                        Button(role: .destructive) {
                            Task { await remove(repository: repository) }
                        } label: {
                            Image(systemName: "bell.slash")
                        }
                        .accessibilityLabel(L10n.PriceWatch.remove)
                    }
                }
                if saved {
                    Label(L10n.PriceWatch.saved, systemImage: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.successText)
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.warning)
                }
            }
            .task(id: card.id) { await loadExisting(repository: repository) }
        }
    }

    /// An existing watch is shown and edited in place: saving a new
    /// threshold preserves its creation date and notification
    /// guards instead of silently replacing the watch.
    private func loadExisting(repository: PriceWatchRepository) async {
        do {
            existingWatch = try await repository.watchItems()
                .first { $0.variantID == card.id }
            if let existingWatch, thresholdText.isEmpty {
                thresholdText = existingWatch.thresholdEUR
                    .formatted(.number.precision(.fractionLength(0...2)))
                    .replacingOccurrences(of: ",", with: ".")
            }
        } catch {
            logger?.error("Failed loading price watch: \(error)")
        }
    }

    private func save(repository: PriceWatchRepository) async {
        let normalized = thresholdText.replacingOccurrences(of: ",", with: ".")
        guard let threshold = Double(normalized), threshold.isFinite, threshold > 0 else {
            errorMessage = L10n.PriceWatch.invalidThreshold
            return
        }
        do {
            let item = existingWatch?.updatingThreshold(threshold)
                ?? PriceWatchItem(card: card, thresholdEUR: threshold)
            try await repository.save(item)
            existingWatch = item
            saved = true
            errorMessage = nil
        } catch {
            logger?.error("Failed saving price watch: \(error)")
            errorMessage = L10n.PriceWatch.loadError
        }
    }

    private func remove(repository: PriceWatchRepository) async {
        do {
            try await repository.deleteWatchItem(variantID: card.id)
            existingWatch = nil
            thresholdText = ""
            saved = false
            errorMessage = nil
        } catch {
            logger?.error("Failed removing price watch: \(error)")
            errorMessage = L10n.PriceWatch.loadError
        }
    }
}
