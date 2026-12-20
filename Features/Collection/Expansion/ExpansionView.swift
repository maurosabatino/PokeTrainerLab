import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem
struct ExpansionView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.deepCollectionRepository) private var deepCollectionRepository
    @Environment(\.priceWatchRepository) private var priceWatchRepository
    /// Defaults to the mosaic so the screen keeps its current
    /// presentation; the row list is opt-in from the toolbar toggle.
    @PTLStoredLayout("expansionCards", default: .grid) private var layout
    @State private var viewModel: ExpansionViewModel
    @State private var selectedCard: ExpansionCardSelection?
    @State private var isViewOptionsPresented = false
    @State private var isWatchlistThresholdPresented = false
    @State private var isDragSelecting = false
    @State private var watchlistThresholdText = ""

    private let cardRepository: CardRepository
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
        offlineDownloads: OfflineDownloadManager? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.preferencesStore = preferencesStore
        self.logger = logger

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
            .navigationTitle(viewModel.set.name)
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
            .toolbar { navigationToolbar }
            .sheet(isPresented: $isViewOptionsPresented) {
                ExpansionViewOptionsSheet(
                    selectedDisplayMode: viewModel.displayMode,
                    selectedSortMode: viewModel.sortMode,
                    activeFiltersCount: viewModel.activeFiltersCount,
                    selectedCardType: viewModel.selectedCardType,
                    selectedTags: viewModel.selectedTags,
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
            .sheet(item: $selectedCard) { selection in
                NavigationStack {
                    CardDetailView(
                        cardID: selection.slot.representativeCard.id,
                        cardLanguage: selection.slot.representativeCard.language,
                        variants: selection.slot.variants,
                        cardRepository: cardRepository,
                        cardOwnershipRepository: cardOwnershipRepository,
                        deckRepository: deckRepository,
                        logger: logger
                    )
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(L10n.Common.close) { selectedCard = nil }
                        }
                    }
                }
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

    @ToolbarContentBuilder
    private var navigationToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if viewModel.isSelectionModeEnabled {
                Button(L10n.Common.cancel) {
                    viewModel.exitSelectionMode()
                }
            }
        }

        if viewModel.isSelectionModeEnabled {
            ToolbarItem(placement: .topBarTrailing) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(L10n.Deep.Bulk.selected(
                        viewModel.selectedSlotIDs.count
                    ))
                    .font(.headline)
                    .foregroundStyle(appTheme.palette.textSecondary)
                    if viewModel.hiddenSelectedCount > 0 {
                        Text(L10n.Deep.Bulk.hiddenSelected(
                            viewModel.hiddenSelectedCount
                        ))
                        .font(.caption2)
                        .foregroundStyle(appTheme.palette.warning)
                    }
                }
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isViewOptionsPresented = true
                } label: {
                    viewOptionsToolbarIcon
                }
                .accessibilityLabel(L10n.Collection.viewOptionsAccessibility)
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                AppOverflowMenu {
                    PTLLayoutPicker(
                        layout: $layout,
                        viewLabel: L10n.Common.view,
                        listLabel: L10n.Common.layoutList,
                        gridLabel: L10n.Common.layoutGrid
                    )
                    Menu {
                        Button(L10n.Common.all) {
                            viewModel.ownedLanguageFilter = nil
                        }
                        ForEach(CardLanguage.ownedCopyLanguages, id: \.identifier) { language in
                            Button {
                                viewModel.ownedLanguageFilter = language
                            } label: {
                                Text(verbatim: language.shortCode)
                            }
                        }
                    } label: {
                        Label(L10n.CardDetail.ownedLanguage, systemImage: "globe")
                    }
                    Button {
                        viewModel.enterSelectionMode()
                    } label: {
                        Label(
                            L10n.Collection.selectCardsAccessibility,
                            systemImage: "checkmark.circle"
                        )
                    }
                    if let stats = viewModel.makeStats() {
                        NavigationLink {
                            ExpansionStatsView(
                                setName: viewModel.set.name,
                                stats: stats
                            )
                        } label: {
                            Label(
                                L10n.Collection.Expansion.Stats.title,
                                systemImage: "chart.bar"
                            )
                        }
                    }
                    if viewModel.canManageOfflineImages {
                        Toggle(
                            L10n.Collection.Expansion.offlineImagesToggle,
                            isOn: Binding(
                                get: { viewModel.isCardImageOptedIn },
                                set: { viewModel.setCardImageOptIn($0) }
                            )
                        )
                    }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var selectionToolbar: some ToolbarContent {
        if viewModel.isSelectionModeEnabled {
            ToolbarItem(placement: .bottomBar) {
                Button(viewModel.allVisibleSelected
                    ? L10n.Deep.Bulk.deselectAll
                    : L10n.Deep.Bulk.selectAll) {
                    if viewModel.allVisibleSelected {
                        viewModel.deselectAll()
                    } else {
                        viewModel.selectAllVisible()
                    }
                }
            }
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                Menu {
                    ForEach(CardLanguage.ownedCopyLanguages, id: \.identifier) { language in
                        Button {
                            viewModel.bulkLanguage = language
                        } label: {
                            Text(verbatim: language.shortCode)
                        }
                    }
                } label: {
                    Text(verbatim: (viewModel.bulkLanguage ?? viewModel.set.language).shortCode)
                }
                .accessibilityLabel(L10n.CardDetail.ownedLanguage)
            }
            ToolbarSpacer(.fixed, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                Button {
                    Task { await viewModel.applyBulkOwnershipDelta(-1) }
                } label: {
                    Image(systemName: "minus.circle")
                }
                .accessibilityLabel(L10n.Deep.Bulk.removeOne)
                .disabled(viewModel.selectedSlotIDs.isEmpty
                    || viewModel.isApplyingBulkOwnership)
            }
            ToolbarSpacer(.fixed, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                Button {
                    Task { await viewModel.applyBulkOwnershipDelta(1) }
                } label: {
                    Image(systemName: "plus.circle")
                }
                .accessibilityLabel(L10n.Deep.Bulk.addOne)
                .disabled(viewModel.selectedSlotIDs.isEmpty
                    || viewModel.isApplyingBulkOwnership)
            }
            ToolbarSpacer(.fixed, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                Menu {
                    ForEach(viewModel.bulkLocations) { location in
                        Button {
                            Task {
                                await viewModel.assignSelectedToLocation(location.id)
                            }
                        } label: {
                            Text(verbatim: location.name)
                        }
                    }
                } label: {
                    Image(systemName: "tray.full")
                }
                .accessibilityLabel(L10n.Deep.Bulk.assignLocation)
                .disabled(viewModel.selectedSlotIDs.isEmpty
                    || viewModel.bulkLocations.isEmpty
                    || viewModel.isApplyingBulkOwnership)
            }
        }
    }

    @ToolbarContentBuilder
    private var watchlistToolbar: some ToolbarContent {
        if viewModel.isSelectionModeEnabled {
            ToolbarSpacer(.fixed, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                Button {
                    isWatchlistThresholdPresented = true
                } label: {
                    Image(systemName: "bell.badge")
                }
                .accessibilityLabel(L10n.Deep.Bulk.watchlist)
                .disabled(viewModel.selectedSlotIDs.isEmpty
                    || viewModel.isApplyingBulkOwnership)
            }
        }
    }

    private var viewOptionsToolbarIcon: some View {
        Image(
            systemName: viewModel.activeFiltersCount > 0
                ? "line.3.horizontal.decrease.circle.fill"
                : "line.3.horizontal.decrease"
        )
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                expansionHeader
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
                layout == .grid ? PTLCardGridLayout.screenInset : PTLSpacing.md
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
                    .tint(appTheme.palette.accent(for: appTheme))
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

    /// Lean header by design: ownership segment and one summary
    /// line, then the grid. The set banner, the statistics card and
    /// the offline-images section used to stack above the cards —
    /// the grid started below the fold and every state change
    /// re-rendered all of it. Statistics live on their own pushed
    /// screen; the offline toggle lives in the overflow menu.
    private var expansionHeader: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            ownershipFilterSegment

            HStack(spacing: PTLSpacing.sm) {
                Text(summaryText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textPrimary)
                if viewModel.isLoading, !viewModel.filteredSlots.isEmpty {
                    PTLInlineLoadingText(text: "Aggiornamento espansione...")
                }
            }
            .padding(.horizontal, PTLSpacing.xs)
        }
    }

    /// Always-visible Tutte/Possedute/Mancanti segment, with slot
    /// counts from the precomputed statistics when available.
    private var ownershipFilterSegment: some View {
        Picker(
            L10n.Collection.Expansion.OwnershipFilter.accessibility,
            selection: Bindable(viewModel).ownershipFilter
        ) {
            ForEach(ExpansionOwnershipFilter.allCases, id: \.self) { filter in
                Text(verbatim: ownershipFilterLabel(filter)).tag(filter)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityLabel(L10n.Collection.Expansion.OwnershipFilter.accessibility)
    }

    private func ownershipFilterLabel(_ filter: ExpansionOwnershipFilter) -> String {
        guard let summary = viewModel.ownershipSummary else { return filter.label }
        let count = switch filter {
        case .all: summary.totalRegularSlotsCount
        case .owned: summary.ownedRegularSlotsCount
        case .missing: max(0, summary.totalRegularSlotsCount - summary.ownedRegularSlotsCount)
        }
        return "\(filter.label) \(count)"
    }

    private var summaryText: String {
        if viewModel.isLoading, viewModel.filteredSlots.isEmpty {
            return L10n.Collection.preparingCards
        }

        switch viewModel.displayMode {
        case .regular:
            if let ownershipSummary = viewModel.ownershipSummary {
                let owned = "\(ownershipSummary.ownedRegularSlotsCount)/\(ownershipSummary.totalRegularSlotsCount)"
                return "Regular · \(owned) slot · \(viewModel.filteredCards.count) varianti"
            }

            return "Regular · \(viewModel.filteredSlots.count) slot · \(viewModel.filteredCards.count) varianti"

        case .master:
            if let ownershipSummary = viewModel.ownershipSummary {
                let owned = "\(ownershipSummary.ownedMasterVariantsCount)/\(ownershipSummary.totalMasterVariantsCount)"
                return "Master · \(owned) varianti · \(viewModel.filteredSlots.count) slot"
            }

            return "Master · \(viewModel.filteredCards.count) varianti · \(viewModel.filteredSlots.count) slot"
        }
    }

    private var cardsContent: some View {
        ExpansionCardsGrid(
            layout: layout,
            slots: viewModel.filteredSlots,
            ownershipBySlotID: viewModel.slotOwnershipSummariesByID,
            relevanceByDeckLimitID: viewModel.relevanceByDeckLimitID,
            isSelecting: viewModel.isSelectionModeEnabled,
            selectedSlotIDs: viewModel.selectedSlotIDs,
            onOpen: { selectedCard = ExpansionCardSelection(slot: $0) },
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

private struct ExpansionCardSelection: Identifiable {
    let slot: CardCollectionSlot
    var id: CollectionSlotIdentity { slot.identity }
}

private struct ExpansionCardsGrid: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.ptlImagePipeline) private var imagePipeline
    let layout: PTLCollectionLayout
    let slots: [CardCollectionSlot]
    let ownershipBySlotID: [String: CardCollectionSlotOwnershipSummary]
    let relevanceByDeckLimitID: [String: CompetitiveRelevance]
    let isSelecting: Bool
    let selectedSlotIDs: Set<String>
    let onOpen: (CardCollectionSlot) -> Void
    let onSelect: (String) -> Void
    let onBeginSelection: (String) -> Void
    @Binding var isDragSelecting: Bool
    let onDragBegin: (String) -> Void
    let onDragUpdate: (String) -> Void
    let onDragEnd: () -> Void
    /// Cell frames for drag hit-testing, held in a reference box so
    /// preference updates never invalidate the grid: storing them in
    /// `@State` fed a preference -> state -> body -> preference loop
    /// that re-rendered every visible cell on each layout pass while
    /// selecting, which hung the screen even in Release.
    @State private var cellFrameBox = ExpansionCellFrameBox()
    /// Scroll-driven artwork prefetch state, in a reference box for
    /// the same reason as `cellFrameBox`: anchor updates from cell
    /// appearance must never invalidate the grid (slice J).
    @State private var prefetchBox = ExpansionPrefetchBox()

    private func slotThumbnail(_ slot: CardCollectionSlot, isSelection: Bool) -> some View {
        CollectionSlotThumbnailView(
            slot: slot,
            ownershipSummary: ownershipBySlotID[slot.id],
            isSelectionModeEnabled: isSelection,
            isSelected: isSelection && selectedSlotIDs.contains(slot.id)
        )
        .overlay(alignment: .topLeading) {
            if let relevance = relevanceByDeckLimitID[slot.representativeCard.identity.deckLimitID] {
                Label(
                    L10n.Collection.Expansion.inDecks(relevance.requiredCopies),
                    systemImage: "square.stack.3d.up.fill"
                )
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(appTheme.palette.accent(for: appTheme), in: Capsule())
                .foregroundStyle(appTheme.palette.onAccent)
                .padding(PTLCardGridLayout.badgeInset)
                .accessibilityLabel(
                    L10n.Collection.Expansion.inDecksAccessibility(
                        copies: relevance.requiredCopies,
                        decks: relevance.deckNames.joined(separator: ", ")
                    )
                )
            }
        }
    }

    var body: some View {
        LazyVGrid(
            columns: layout == .grid
                ? PTLCollectionLayout.gridColumns
                : [GridItem(.flexible())],
            spacing: layout == .grid ? PTLCardGridLayout.rowSpacing : PTLSpacing.sm
        ) {
            ForEach(Array(slots.enumerated()), id: \.element.id) { index, slot in
                slotCell(slot)
                    .background(cellFrameReporter(slot.id))
                    .onAppear { schedulePrefetch(after: index) }
            }
        }
        .coordinateSpace(name: Self.gridCoordinateSpace)
        .onPreferenceChange(ExpansionCellFramePreferenceKey.self) { frames in
            // Only tracked while selecting; visible cells only. The
            // box mutation does not invalidate any view.
            if isSelecting, cellFrameBox.frames != frames {
                cellFrameBox.frames = frames
            }
        }
        .simultaneousGesture(dragSelectionGesture, isEnabled: isSelecting)
        .sensoryFeedback(.selection, trigger: selectedSlotIDs.count)
        .onDisappear { prefetchBox.cancel() }
    }

    /// Warms artwork for the bounded window just past the furthest
    /// materialised cell (`PTLImagePrefetchWindow`), subordinate to
    /// visible work on every axis: debounced so a fast fling cancels
    /// before anything starts, at most two disk-only prefetches at a
    /// time, all at `.prefetch` priority behind visible cells in the
    /// shared download gate, and cancelled on leaving the screen.
    /// Never the whole set (slice J; artwork stays on-demand per
    /// `ImageDownloadPolicy`, this only looks one window ahead of
    /// where the user actually scrolled).
    private func schedulePrefetch(after index: Int) {
        let fingerprint = "\(slots.count)|\(slots.first?.id ?? "")"
        guard prefetchBox.shouldSchedule(anchor: index, fingerprint: fingerprint) else {
            return
        }
        let urls = PTLImagePrefetchWindow.urls(
            in: slots.map { $0.representativeCard.images.front },
            after: index
        )
        guard !urls.isEmpty else { return }
        let pipeline = imagePipeline
        prefetchBox.replace(with: Task(priority: .background) {
            // Debounce: the next anchor update cancels this task, so
            // prefetch only starts once scrolling settles.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            for pairStart in stride(from: 0, to: urls.count, by: 2) {
                guard !Task.isCancelled else { return }
                let pair = Array(urls[pairStart ..< min(pairStart + 2, urls.count)])
                await withTaskGroup(of: Void.self) { group in
                    for url in pair {
                        group.addTask {
                            _ = await pipeline.prefetch(.prefetch(url: url))
                        }
                    }
                }
            }
        })
    }

    private static let gridCoordinateSpace = "expansionCardsGrid"

    @ViewBuilder
    private func cellFrameReporter(_ slotID: String) -> some View {
        if isSelecting {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: ExpansionCellFramePreferenceKey.self,
                    value: [slotID: proxy.frame(in: .named(Self.gridCoordinateSpace))]
                )
            }
        }
    }

    /// Photos-style swipe selection: a mostly-horizontal drag across
    /// cells sweeps a range; a mostly-vertical drag stays a scroll.
    /// Once active, the parent disables scrolling until the drag ends.
    private var dragSelectionGesture: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named(Self.gridCoordinateSpace))
            .onChanged { value in
                if isDragSelecting {
                    if let slotID = slotID(at: value.location) {
                        onDragUpdate(slotID)
                    }
                    return
                }
                let horizontal = abs(value.translation.width)
                let vertical = abs(value.translation.height)
                guard horizontal > 14, horizontal > vertical * 1.2,
                      let anchorID = slotID(at: value.startLocation) else {
                    return
                }
                isDragSelecting = true
                onDragBegin(anchorID)
                if let slotID = slotID(at: value.location) {
                    onDragUpdate(slotID)
                }
            }
            .onEnded { _ in
                if isDragSelecting {
                    onDragEnd()
                }
                isDragSelecting = false
            }
    }

    private func slotID(at point: CGPoint) -> String? {
        cellFrameBox.frames.first { $0.value.contains(point) }?.key
    }

    @ViewBuilder
    private func slotCell(_ slot: CardCollectionSlot) -> some View {
        if isSelecting {
            Button {
                onSelect(slot.id)
            } label: {
                slotContent(slot, isSelection: true)
            }
            .buttonStyle(.plain)
        } else {
            Button {
                onOpen(slot)
            } label: {
                slotContent(slot, isSelection: false)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button {
                    onBeginSelection(slot.id)
                } label: {
                    Label(
                        L10n.Collection.selectCardsAccessibility,
                        systemImage: "checkmark.circle"
                    )
                }
            }
        }
    }
    @ViewBuilder
    private func slotContent(_ slot: CardCollectionSlot, isSelection: Bool) -> some View {
        switch layout {
        case .grid:
            slotThumbnail(slot, isSelection: isSelection)
        case .list:
            ExpansionCardRowView(
                slot: slot,
                ownershipSummary: ownershipBySlotID[slot.id],
                relevance: relevanceByDeckLimitID[slot.representativeCard.identity.deckLimitID],
                isSelectionModeEnabled: isSelection,
                isSelected: isSelection && selectedSlotIDs.contains(slot.id)
            )
        }
    }
}


/// Prefetch anchor/task store deliberately outside SwiftUI
/// observation: cell appearance updates it, nothing renders from it.
/// The anchor only moves in steps, so appearing cells do not restart
/// the debounce for every row; a fingerprint change (filter/sort)
/// resets it, and scrolling far back up re-anchors instead of
/// warming a segment the user already left. Only touched from view
/// appearance callbacks, like `ExpansionCellFrameBox`.
private final class ExpansionPrefetchBox {
    private var anchor = -1
    private var fingerprint = ""
    private var task: Task<Void, Never>?

    func shouldSchedule(anchor index: Int, fingerprint: String) -> Bool {
        if fingerprint != self.fingerprint {
            self.fingerprint = fingerprint
            anchor = -1
            task?.cancel()
            task = nil
        }
        if index > anchor + 2 || anchor - index > PTLImagePrefetchWindow.lookahead {
            anchor = index
            return true
        }
        return false
    }

    func replace(with task: Task<Void, Never>) {
        self.task?.cancel()
        self.task = task
    }

    func cancel() {
        task?.cancel()
        task = nil
        anchor = -1
    }
}

/// Mutable cell-frame store deliberately outside SwiftUI observation:
/// hit-testing reads it from the drag gesture, nothing renders from it.
private final class ExpansionCellFrameBox {
    var frames: [String: CGRect] = [:]
}

/// Visible cell frames in grid coordinates, reported only while
/// selection mode is on so drag selection can hit-test swept cells
/// without tracking geometry during normal scrolling.
private struct ExpansionCellFramePreferenceKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}
