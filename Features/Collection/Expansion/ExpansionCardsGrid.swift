import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct CardBrowserGrid<Slot: CardBrowserItem, Destination: View>: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.ptlImagePipeline) private var imagePipeline
    @Environment(\.cardPricingRepository) private var pricingRepository
    @Environment(\.cardTraderWorkspace) private var cardTraderWorkspace
    @Environment(\.marketplacePreferencesStore) private var marketplaceStore
    let layout: PTLCollectionLayout
    let gridOptions: ExpansionGridOptions
    let listOptions: ExpansionListOptions
    let graysMissingArtwork: Bool
    let canEdit: Bool
    let isEditing: Bool
    let editLanguage: CardLanguage
    let countFor: (PokemonCard) -> Int
    let updateCopies: (PokemonCard, Int) -> Void
    let slots: [Slot]
    let ownershipBySlotID: [String: CardCollectionSlotOwnershipSummary]
    let relevanceByDeckLimitID: [String: CompetitiveRelevance]
    let isSelecting: Bool
    let selectedSlotIDs: Set<String>
    let onOpen: (Slot) -> Void
    let destination: (Slot) -> Destination
    let onSelect: (String) -> Void
    let onBeginSelection: (String) -> Void
    @Binding var isDragSelecting: Bool
    let onDragBegin: (String) -> Void
    let onDragUpdate: (String) -> Void
    let onDragEnd: () -> Void
    var allowsSelection = true
    var identifierPrefix = "expansion.card"
    var onAppearSlot: (Slot) -> Void = { _ in }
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
    @State private var cachedPrices: [String: Double] = [:]
    @State private var cachedPricePreferences: MarketplacePreferences?

    private var visibleColumns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? min(2, gridOptions.effectiveColumns) : gridOptions.effectiveColumns
        return Array(repeating: GridItem(.flexible(), spacing: PTLCardGridLayout.columnSpacing, alignment: .top), count: count)
    }

    var body: some View {
        LazyVGrid(
            columns: layout == .grid
                ? visibleColumns
                : [GridItem(.flexible())],
            spacing: layout == .grid ? PTLCardGridLayout.rowSpacing : 0
        ) {
            // The enumerated collection stays lazy; materializing it here copied
            // every slot on each SwiftUI update, even for cells outside the viewport.
            ForEach(slots.enumerated(), id: \.element.id) { index, slot in
                slotCell(slot)
                    .background(cellFrameReporter(slot.id))
                    .onAppear {
                        schedulePrefetch(after: index)
                        onAppearSlot(slot)
                    }
            }
        }
        .coordinateSpace(name: Self.gridCoordinateSpace)
        .task(id: priceRequest) { await loadCachedPrices() }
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
        let fingerprint = "\(slots.count)|\(slots.first?.id ?? "")|\(slots.last?.id ?? "")"
        guard prefetchBox.shouldSchedule(anchor: index, fingerprint: fingerprint) else {
            return
        }
        let urls = PTLImagePrefetchWindow.urls(in: slots, after: index) {
            $0.browserCard.images.front
        }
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

    private static var gridCoordinateSpace: String { "cardBrowserGrid" }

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
    private func slotCell(_ slot: Slot) -> some View {
        if layout == .list {
            HStack(spacing: PTLSpacing.xxs) {
                openSlotButton(slot)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if showsInlineEditor {
                    quickControls(slot)
                }
            }
            .overlay(alignment: .bottom) {
                Divider().allowsHitTesting(false)
            }
        } else {
            openSlotButton(slot)
        }
    }

    private var priceRequest: ExpansionCachedPriceLookup.Request? {
        guard layout == .grid ? gridOptions.priceVisible : listOptions.showPrice else { return nil }
        return ExpansionCachedPriceLookup.request(for: slots, preferences: marketplaceStore?.preferences ?? .default)
    }

    private func cachedPrice(for slot: Slot) -> Double? {
        guard cachedPricePreferences == (marketplaceStore?.preferences ?? .default) else { return nil }
        return cachedPrices[slot.browserCard.identity.variantID]
    }

    private func loadCachedPrices() async {
        guard let request = priceRequest else {
            cachedPrices = [:]
            cachedPricePreferences = nil
            return
        }
        // Never keep a price from a disabled source after preferences change.
        let ids = request.ids
        let retained = cachedPricePreferences == request.preferences ? cachedPrices.filter { ids.contains($0.key) } : [:]
        if cachedPrices != retained { cachedPrices = retained }
        cachedPricePreferences = request.preferences
        guard !ids.isEmpty else { return }

        var cardTrader: [String: Double] = [:]
        if let workspace = cardTraderWorkspace, !request.cardTraderIDs.isEmpty {
            let preferencesRepository = workspace.preferencesRepository
            let mappings = workspace.mappingStore
            let quotes = workspace.quoteCache
            // Defaults caches are decoded once each, off the UI actor. Never
            // touch the token store or the network for collection rendering.
            cardTrader = await Task.detached(priority: .utility) {
                ExpansionCachedPriceLookup.cardTraderValues(
                    request: request, preferences: preferencesRepository.load(), mappings: mappings, quotes: quotes
                )
            }.value
        }
        guard !Task.isCancelled else { return }
        let fallback = request.cardmarketIDs.subtracting(cardTrader.keys)
        var cardmarket: [String: Double] = [:]
        if let pricingRepository, !fallback.isEmpty {
            do {
                let records = try await pricingRepository.pricing(variantIDs: Array(fallback))
                try Task.checkCancellation()
                cardmarket = await Task.detached(priority: .utility) {
                    ExpansionCachedPriceLookup.values(records: records, requested: fallback)
                }.value
            } catch { /* Missing stored values remain unavailable. */ }
        }
        guard !Task.isCancelled, request == priceRequest else { return }
        let prices = ExpansionCachedPriceLookup.preferred(cardTrader: cardTrader, cardmarket: cardmarket)
        if cachedPrices != prices { cachedPrices = prices }
    }

    private var showsInlineEditor: Bool {
        layout == .list && !isSelecting && listOptions.quickEdit && canEdit
    }

    private func openSlotButton(_ slot: Slot) -> some View {
        Group {
            if allowsSelection {
                Button {
                    if isSelecting { onSelect(slot.id) } else { onOpen(slot) }
                } label: { slotContent(slot) }
                .contextMenu {
                    if !isSelecting {
                        Button { onBeginSelection(slot.id) } label: {
                            Label(L10n.Collection.selectCardsAccessibility, systemImage: "checkmark.circle")
                        }
                    }
                }
            } else {
                // Native NavigationLink with the exact current browsing model;
                // repeated artist routes cannot resolve through a previous page's path.
                NavigationLink { destination(slot) } label: { slotContent(slot) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(identifierPrefix).\(slot.browserCard.id)")
    }

    @ViewBuilder
    private func slotContent(_ slot: Slot) -> some View {
        let relevance = relevanceByDeckLimitID[slot.browserCard.identity.deckLimitID]
        let isSelected = isSelecting && selectedSlotIDs.contains(slot.id)
        switch layout {
        case .grid:
            CardBrowserArtworkCell(
                slot: slot, ownership: ownershipBySlotID[slot.id], options: gridOptions,
                isSelecting: isSelecting, isSelected: isSelected, relevance: relevance,
                graysMissingArtwork: graysMissingArtwork, cachedPrice: cachedPrice(for: slot)
            )
        case .list:
            CardBrowserRow(
                slot: slot, ownershipSummary: ownershipBySlotID[slot.id],
                relevance: relevance, options: listOptions, isSelectionModeEnabled: isSelecting,
                isSelected: isSelected, showsInlineEditor: showsInlineEditor,
                graysMissingArtwork: graysMissingArtwork, cachedPrice: cachedPrice(for: slot)
            )
        }
    }

    private func quickControls(_ slot: Slot) -> some View {
        let count = slot.browserEditingVariants.reduce(0) { partial, card in partial.saturatedAdding(countFor(card)) }
        return HStack(spacing: 0) {
            quickControl(slot, delta: -1)
            if listOptions.showQuantity {
                VStack(spacing: 0) {
                    Text(count, format: .number).font(.caption.weight(.medium).monospacedDigit())
                    Text(editLanguage.shortCode).font(.caption2)
                }
                .foregroundStyle(appTheme.palette.textSecondary)
                .accessibilityLabel(ExpansionPresentationText.copiesInLanguage)
                .accessibilityValue("\(count) · \(editLanguage.shortCode)")
                .accessibilityIdentifier("expansion.quickEdit.count.\(slot.browserCard.id)")
            }
            quickControl(slot, delta: 1)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func quickControl(_ slot: Slot, delta: Int) -> some View {
        let label = delta < 0 ? L10n.Deep.Bulk.removeOne : L10n.Deep.Bulk.addOne
        let eligible = delta < 0 ? slot.browserEditingVariants.filter { countFor($0) > 0 } : slot.browserEditingVariants
        if slot.browserHasMultipleVariants {
            Menu {
                Section(ExpansionPresentationText.choosePrinting) {
                    ForEach(eligible, id: \.id) { card in
                        Button {
                            updateCopies(card, delta)
                        } label: {
                            Text(printingChoice(card))
                        }
                    }
                }
            } label: {
                quickIcon(delta)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .disabled(eligible.isEmpty || isEditing)
            .accessibilityLabel(label)
            .accessibilityHint(ExpansionPresentationText.choosePrinting)
            .accessibilityIdentifier(quickControlID(slot, delta: delta))
        } else {
            Button {
                if let card = slot.browserEditingVariants.first { updateCopies(card, delta) }
            } label: {
                quickIcon(delta)
            }
            .buttonStyle(.plain)
            .disabled(eligible.isEmpty || isEditing)
            .accessibilityLabel(label)
            .accessibilityIdentifier(quickControlID(slot, delta: delta))
        }
    }

    private func quickIcon(_ delta: Int) -> some View {
        Image(systemName: delta < 0 ? "minus" : "plus")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(appTheme.palette.accentText)
            .frame(width: 26, height: 26)
            .background(appTheme.palette.accentSoft, in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func quickControlID(_ slot: Slot, delta: Int) -> String {
        "expansion.quickEdit.\(delta < 0 ? "remove" : "add").\(slot.browserCard.id)"
    }

    private func printingChoice(_ card: PokemonCard) -> String {
        let primary = "\(card.setAbbreviation) \(card.collectorNumber.full)"
        return [primary, CardPrintingPresentation.finishLabel(for: card)]
            .compactMap { $0 }.joined(separator: " · ")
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

/// Every non-editable catalog or collection surface delegates rendering to
/// this exact grid/list/binder implementation. The expansion browser uses
/// the same renderers with its existing drag-selection and edit callbacks.
struct CardBrowserContent<Slot: CardBrowserItem, Destination: View>: View {
    let slots: [Slot]
    let ownership: [String: CardCollectionSlotOwnershipSummary]
    let presentation: ExpansionPresentation
    @Binding var page: Int
    let identifierPrefix: String
    let destination: (Slot) -> Destination
    var onAppearSlot: (Slot) -> Void = { _ in }

    var body: some View {
        if presentation.layout == .binder {
            CardBrowserBinder(
                slots: slots, visibleSlotIDs: Set(slots.map(\.id)),
                ownedSlotIDs: Set(ownership.values.filter(\.isOwned).map(\.slotID)),
                options: presentation.binder, graysMissingArtwork: presentation.graysMissingArtwork,
                page: $page, onOpen: { _ in }, destination: destination,
                identifierPrefix: "\(identifierPrefix).binder", knownOwnershipIDs: Set(ownership.keys), usesNavigationLink: true, onAppearSlot: onAppearSlot
            )
        } else {
            CardBrowserGrid(
                layout: presentation.layout == .list ? .list : .grid,
                gridOptions: presentation.grid, listOptions: presentation.list,
                graysMissingArtwork: presentation.graysMissingArtwork,
                canEdit: false, isEditing: false, editLanguage: .appDefault,
                countFor: { _ in 0 }, updateCopies: { _, _ in }, slots: slots,
                ownershipBySlotID: ownership, relevanceByDeckLimitID: [:],
                isSelecting: false, selectedSlotIDs: [], onOpen: { _ in }, destination: destination, onSelect: { _ in },
                onBeginSelection: { _ in }, isDragSelecting: .constant(false),
                onDragBegin: { _ in }, onDragUpdate: { _ in }, onDragEnd: {},
                allowsSelection: false, identifierPrefix: identifierPrefix, onAppearSlot: onAppearSlot
            )
        }
    }
}
