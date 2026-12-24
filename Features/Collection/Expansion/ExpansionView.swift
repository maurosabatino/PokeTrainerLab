import PokeTrainerLabData
import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem
struct ExpansionView: View {
    @Environment(\.appTheme) var appTheme
    @Environment(\.deepCollectionRepository) private var deepCollectionRepository
    @Environment(\.priceWatchRepository) private var priceWatchRepository
    @ScaledMetric(relativeTo: .footnote) private var presentationIconWidth = 13.0
    @ScaledMetric(relativeTo: .footnote) private var presentationChevronWidth = 8.0
    @State private var presentation: ExpansionPresentation
    @State private var binderPage: Int
    @State var isPresentationSheetPresented = false
    private let presentationStore = ExpansionPresentationStore()
    @State var viewModel: ExpansionViewModel
    @State private var selectedCard: ExpansionCardSelection?
    @FocusState private var isCardSearchFocused: Bool
    @State private var isCardSearchKeyboardVisible = false
    @State private var queuedCard: ExpansionCardSelection?
    @State var statsRoute: ExpansionStatsRoute?
    @State var isViewOptionsPresented = false
    @State var isWatchlistThresholdPresented = false
    @State private var isDragSelecting = false
    @State private var watchlistThresholdText = ""

    private let cardRepository: CardRepository
    private let familyTitle: String?
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let preferencesStore: ExpansionViewPreferencesStore?
    private let logger: AppLogger?

    init(
        set: CardSet,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        syncOrchestrator: (any CardSyncService)? = nil,
        preferencesStore: ExpansionViewPreferencesStore? = nil,
        logger: AppLogger? = nil,
        offlineDownloads: OfflineDownloadManager? = nil,
        familyTitle: String? = nil
    ) {
        self.cardRepository = cardRepository
        self.familyTitle = familyTitle
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.preferencesStore = preferencesStore
        self.logger = logger
        let savedPresentation = presentationStore.load(set: set)
        _presentation = State(initialValue: savedPresentation)
        let page = savedPresentation.binder.rememberPage ? presentationStore.page(set: set) : 0
        _binderPage = State(initialValue: page)

        _viewModel = State(
            initialValue: ExpansionViewModel(
                set: set,
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
                syncOrchestrator: syncOrchestrator,
                preferencesStore: preferencesStore,
                logger: logger,
                offlineDownloads: offlineDownloads
            )
        )
    }

    var body: some View {
        content
            .navigationTitle(familyTitle ?? viewModel.set.name)
            .navigationBarTitleDisplayMode(.inline)
            // Selection mode owns horizontal swipes (drag-select like
            // Apple Photos): hiding the back button also disables the
            // interactive pop gesture, so a selection swipe starting
            // near the leading edge cannot navigate back. Cancel in
            // the toolbar is the explicit exit.
            .navigationBarBackButtonHidden(viewModel.isSelectionModeEnabled)
            .searchable(
                text: Bindable(viewModel).searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: L10n.Collection.expansionSearchPrompt
            )
            .searchFocused($isCardSearchFocused)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                if isCardSearchFocused { isCardSearchKeyboardVisible = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
                isCardSearchKeyboardVisible = false
                openQueuedCard()
            }
            .task(id: queuedCard?.id) {
                // A hardware keyboard needs no UIKit hide transition.
                await Task.yield()
                guard !Task.isCancelled else { return }
                if !isCardSearchKeyboardVisible { openQueuedCard() }
            }
            .toolbar { navigationToolbar }
            .navigationDestination(item: $statsRoute) { route in
                ExpansionStatsView(setName: route.setName, stats: route.stats)
            }
            .sheet(isPresented: $isPresentationSheetPresented) {
                CardBrowserPresentationSheet(
                    presentation: $presentation,
                    sampleSlots: Array(viewModel.binderSlots.prefix(25)),
                    ownedSlotIDs: viewModel.binderOwnedIDs
                )
            }
            .onChange(of: presentation) { _, new in
                presentationStore.save(new, set: viewModel.set)
                presentationStore.savePage(new.binder.rememberPage ? binderPage : 0, set: viewModel.set)
            }
            .onChange(of: binderPage) { _, page in
                if presentation.binder.rememberPage {
                    presentationStore.savePage(page, set: viewModel.set)
                }
            }
            .sheet(isPresented: $isViewOptionsPresented) {
                ExpansionViewOptionsSheet(
                    selectedDisplayMode: viewModel.displayMode,
                    selectedSortMode: viewModel.sortMode,
                    activeFiltersCount: viewModel.activeFiltersCount,
                    selectedCardType: viewModel.selectedCardType,
                    selectedTags: viewModel.selectedTags,
                    ownershipFilter: Bindable(viewModel).ownershipFilter,
                    ownershipCounts: ownershipCounts,
                    onSelectDisplayMode: viewModel.selectDisplayMode,
                    onSelectSortMode: viewModel.selectSortMode,
                    onSelectCardType: viewModel.selectCardType,
                    onToggleTag: viewModel.toggleTag,
                    competitiveOnly: viewModel.competitiveOnly,
                    onSetCompetitiveOnly: viewModel.setCompetitiveOnly,
                    onResetFilters: viewModel.resetFilters
                )
            }
            .toolbar {
                selectionToolbar
                watchlistToolbar
            }
            .alert(
                L10n.Deep.Bulk.watchlist,
                isPresented: $isWatchlistThresholdPresented
            ) {
                TextField(L10n.Deep.Bulk.threshold, text: $watchlistThresholdText)
                    .keyboardType(.decimalPad)
                Button(L10n.Common.cancel, role: .cancel) {}
                Button(L10n.Common.done) {
                    let normalized = watchlistThresholdText
                        .replacingOccurrences(of: ",", with: ".")
                    if let threshold = Double(normalized) {
                        Task {
                            await viewModel.addSelectedToWatchlist(
                                thresholdEUR: threshold
                            )
                        }
                    }
                }
                .disabled(Double(
                    watchlistThresholdText.replacingOccurrences(of: ",", with: ".")
                ) == nil)
            }
            .navigationDestination(item: $selectedCard) { selection in
                CardDetailView(
                    cardID: selection.slot.representativeCard.id,
                    cardLanguage: selection.slot.representativeCard.language,
                    variants: selection.slot.variants,
                    browseCards: selection.browseCards,
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    logger: logger
                )
            }
            .onChange(of: selectedCard?.id) { previous, current in
                if previous != nil, current == nil { Task { await viewModel.refreshOwnership() } }
            }
            .onReceive(NotificationCenter.default.publisher(for: .userDataSyncDidApply).receive(on: DispatchQueue.main)) { _ in
                Task { await viewModel.refreshOwnership() }
            }
            .task {
                viewModel.configure(
                    deepRepository: deepCollectionRepository,
                    priceWatchRepository: priceWatchRepository
                )
                await viewModel.load()
                await viewModel.loadBulkLocations()
            }
    }

    /// The detail and the native search field must not animate competing
    /// presentations. Leave the query in place so Back keeps the same results.
    private func openCard(_ slot: CardCollectionSlot) {
        guard selectedCard == nil, queuedCard == nil else { return }
        let selection = ExpansionCardSelection(
            slot: slot, browseCards: viewModel.filteredSlots.map { CardSummary(card: $0.representativeCard) }
        )
        if isCardSearchFocused || isCardSearchKeyboardVisible {
            queuedCard = selection
            isCardSearchFocused = false
        } else {
            selectedCard = selection
        }
    }

    private func openQueuedCard() {
        guard !isCardSearchFocused, !isCardSearchKeyboardVisible,
              selectedCard == nil, let selection = queuedCard else { return }
        queuedCard = nil
        selectedCard = selection
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                expansionHeader
                if let quickEditError = viewModel.quickEditError {
                    Label(quickEditError, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.warning)
                }
                if let bulkStatusMessage = viewModel.bulkStatusMessage {
                    Label(bulkStatusMessage, systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(appTheme.palette.successText)
                }
                if let syncWarningMessage = viewModel.syncWarningMessage, !viewModel.filteredSlots.isEmpty {
                    partialSyncBanner(message: syncWarningMessage)
                }
                bodyContent
            }
            // Minimal mosaic margin in grid presentation so the
            // artwork fills the width; list keeps regular padding.
            .padding(
                .horizontal,
                presentation.layout == .grid ? PTLCardGridLayout.screenInset : PTLSpacing.md
            )
            .padding(.vertical, PTLSpacing.md)
        }
        .scrollDisabled(isDragSelecting)
        .background(appTheme.palette.background)
    }

    @ViewBuilder
    private var bodyContent: some View {
        if viewModel.isDownloadingCards {
            VStack(spacing: PTLSpacing.md) {
                PTLInlineLoadingText(text: L10n.Collection.Expansion.downloadingCards)
                ProgressView()
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 280)
                    .tint(appTheme.palette.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, PTLSpacing.xl)
        } else if viewModel.isLoading, viewModel.filteredSlots.isEmpty {
            PTLCardSkeletonGrid()
                .padding(.top, PTLSpacing.xs)
        } else if let errorMessage = viewModel.errorMessage, viewModel.filteredSlots.isEmpty {
            PTLStateView(
                PTLStateContent(
                    kind: .error,
                    title: L10n.Collection.Expansion.loadErrorTitle,
                    message: errorMessage,
                    actionTitle: viewModel.canRetrySync ? L10n.Collection.Expansion.retrySync : nil
                )
            ) {
                Task { await viewModel.retrySync() }
            }
            .padding(.top, PTLSpacing.lg)
        } else if presentation.layout == .binder, !viewModel.isSelectionModeEnabled, !viewModel.binderSlots.isEmpty {
            CardBrowserBinder(
                slots: viewModel.binderSlots,
                visibleSlotIDs: viewModel.binderVisibleIDs,
                ownedSlotIDs: viewModel.binderOwnedIDs,
                options: presentation.binder,
                graysMissingArtwork: presentation.graysMissingArtwork,
                page: $binderPage,
                onOpen: openCard, destination: { _ in EmptyView() }
            )
        } else if viewModel.filteredSlots.isEmpty {
            PTLStateView(
                PTLStateContent(
                    kind: .noResults,
                    title: L10n.Collection.Expansion.noCardsTitle,
                    message: L10n.Collection.Expansion.noCardsMessage
                )
            )
            .padding(.top, PTLSpacing.lg)
        } else {
            cardsContent
        }
    }

    private func partialSyncBanner(message: String) -> some View {
        HStack(alignment: .top, spacing: PTLSpacing.sm) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(appTheme.palette.warning)
            Text(message)
                .font(.footnote)
                .foregroundStyle(appTheme.palette.textPrimary)
            Spacer()
            if viewModel.canRetrySync {
                Button(L10n.Collection.Expansion.retrySync) {
                    Task { await viewModel.retrySync() }
                }
                .font(.footnote.weight(.semibold))
            }
        }
        .padding(PTLSpacing.sm)
        .background(appTheme.palette.warning.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.md))
        .accessibilityElement(children: .combine)
    }

    /// Lean header by design: controls and one summary
    /// line, then the grid. The set banner, the statistics card and
    /// the offline-images section used to stack above the cards —
    /// the grid started below the fold and every state change
    /// re-rendered all of it. Statistics live on their own pushed
    /// screen; the offline toggle lives in the overflow menu.
    private var expansionHeader: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            if !viewModel.isSelectionModeEnabled {
                presentationControls
            }
            completionLine
                .padding(.horizontal, PTLSpacing.xs)
        }
    }

    private var presentationControls: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .center, spacing: PTLSpacing.xs) {
                Button {
                    isPresentationSheetPresented = true
                } label: {
                    presentationChip(ExpansionPresentationText.title(presentation.layout), icon: "rectangle.3.group", selected: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.Common.view)
                .accessibilityValue(ExpansionPresentationText.title(presentation.layout))
                .accessibilityIdentifier("expansion.presentation.open")

                Menu {
                    Button {
                        viewModel.selectDisplayMode(.regular)
                    } label: {
                        selectionLabel(ExpansionPresentationText.grouped, selected: viewModel.displayMode == .regular)
                    }
                    Button {
                        viewModel.selectDisplayMode(.master)
                    } label: {
                        selectionLabel(ExpansionPresentationText.separated, selected: viewModel.displayMode == .master)
                    }
                } label: {
                    presentationChip(ExpansionPresentationText.variants, icon: "square.on.square")
                }
                .accessibilityValue(viewModel.displayMode == .regular
                    ? ExpansionPresentationText.grouped : ExpansionPresentationText.separated)
                .accessibilityIdentifier("expansion.presentation.variants")

                Menu {
                    ForEach(ExpansionSortMode.allCases, id: \.self) { mode in
                        Button {
                            viewModel.selectSortMode(mode)
                        } label: {
                            selectionLabel(mode.title, selected: viewModel.sortMode == mode)
                        }
                    }
                } label: {
                    presentationChip(L10n.Collection.sort, icon: "arrow.up.arrow.down")
                }
                .accessibilityValue(viewModel.sortMode.title)
                .accessibilityIdentifier("expansion.presentation.sort")
                .disabled(presentation.layout == .binder)
            }
            .padding(.horizontal, PTLSpacing.xxs)
        }
        .scrollIndicators(.hidden)
    }

    private func presentationChip(_ title: String, icon: String, selected: Bool = false) -> some View {
        HStack(alignment: .center, spacing: 5) {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .frame(width: presentationIconWidth)
                .accessibilityHidden(true)

            Text(verbatim: title)
                .font(.footnote.weight(.medium))

            Image(systemName: "chevron.down")
                .font(.caption2.weight(.semibold))
                .frame(width: presentationChevronWidth)
                .accessibilityHidden(true)
        }
        .foregroundStyle(selected ? appTheme.palette.accentText : appTheme.palette.textSecondary)
        .padding(.horizontal, PTLSpacing.xs)
        .padding(.vertical, 6)
        .frame(minHeight: 34, alignment: .center)
        .background(selected ? appTheme.palette.accentSoft : appTheme.palette.surfaceMuted, in: Capsule())
        // Keep the tap target independent of the visible capsule. At larger
        // text sizes the label can expand and the strip scrolls instead of clipping.
        .frame(minWidth: 44, minHeight: 44, alignment: .center)
        .contentShape(Rectangle())
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func selectionLabel(_ title: String, selected: Bool) -> some View {
        if selected {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    private var ownershipCounts: [ExpansionOwnershipFilter: Int] {
        guard let summary = viewModel.ownershipSummary else { return [:] }
        let countsPrintings = viewModel.displayMode == .master && presentation.layout != .binder
        let total = countsPrintings ? summary.totalMasterVariantsCount : summary.totalRegularSlotsCount
        let owned = countsPrintings ? summary.ownedMasterVariantsCount : summary.ownedRegularSlotsCount
        return [.all: total, .owned: owned, .missing: max(0, total - owned)]
    }

    @ViewBuilder
    private var completionLine: some View {
        if let summary = viewModel.ownershipSummary {
            let countsPrintings = viewModel.displayMode == .master && presentation.layout != .binder
            let owned = countsPrintings ? summary.ownedMasterVariantsCount : summary.ownedRegularSlotsCount
            let total = countsPrintings ? summary.totalMasterVariantsCount : summary.totalRegularSlotsCount
            if total > 0 {
                let caption = countsPrintings ? ExpansionPresentationText.collectedPrintings : ExpansionPresentationText.collectedCards
                HStack(spacing: PTLSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(owned) / \(total)")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(appTheme.palette.textPrimary)
                        Text(caption)
                            .font(.caption2)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    ProgressView(value: Double(min(owned, total)), total: Double(total))
                        .tint(appTheme.palette.accent)
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("expansion.presentation.progress")
            }
        }
    }

    private var cardsContent: some View {
        CardBrowserGrid(
            layout: presentation.layout == .list ? .list : .grid,
            gridOptions: presentation.grid,
            listOptions: presentation.list,
            graysMissingArtwork: presentation.graysMissingArtwork,
            canEdit: viewModel.canQuickEdit,
            isEditing: viewModel.isQuickEditing || viewModel.isApplyingBulkOwnership,
            editLanguage: viewModel.quickEditLanguage,
            countFor: { viewModel.quickEditCount(for: $0) },
            updateCopies: { card, delta in
                Task { await viewModel.quickEditOwnership(card, delta: delta) }
            },
            slots: viewModel.filteredSlots,
            ownershipBySlotID: viewModel.slotOwnershipSummariesByID,
            relevanceByDeckLimitID: viewModel.relevanceByDeckLimitID,
            isSelecting: viewModel.isSelectionModeEnabled,
            selectedSlotIDs: viewModel.selectedSlotIDs,
            onOpen: openCard,
            destination: { _ in EmptyView() },
            onSelect: { viewModel.toggleSelection(slotID: $0) },
            onBeginSelection: {
                viewModel.enterSelectionMode()
                viewModel.toggleSelection(slotID: $0)
            },
            isDragSelecting: $isDragSelecting,
            onDragBegin: { viewModel.beginDragSelection(slotID: $0) },
            onDragUpdate: { viewModel.updateDragSelection(toSlotID: $0) },
            onDragEnd: { viewModel.endDragSelection() }
        )
    }
}

private struct ExpansionCardSelection: Identifiable, Hashable {
    let slot: CardCollectionSlot
    let browseCards: [CardSummary]
    var id: CollectionSlotIdentity { slot.identity }
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.slot.representativeCard.identity.variantID == rhs.slot.representativeCard.identity.variantID
    }
    func hash(into hasher: inout Hasher) {
        hasher.combine(slot.representativeCard.identity.variantID)
    }
}
