import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct PriceWatchView: View {
    @Environment(\.appTheme) private var appTheme
    @PTLStoredLayout("priceWatch") private var layout
    @State private var viewModel: PriceWatchViewModel
    @State private var openedItem: PriceWatchItem?

    init(
        repository: PriceWatchRepository,
        pricingProvider: (any CardPricingProvider)? = nil,
        cardTraderWorkspace: CardTraderWorkspace? = nil,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(initialValue: PriceWatchViewModel(
            repository: repository, pricingProvider: pricingProvider,
            cardTraderWorkspace: cardTraderWorkspace, logger: logger
        ))
    }

    var body: some View {
        // One scroll view and one lazy grid for both presentations, the
        // Collection/Decks pattern. The mosaic used to be a LazyVGrid
        // inside a single List row, so every cell was created up front
        // (no laziness) and toggling destroyed scroll position and
        // cells; now toggling only changes the columns and the cell
        // content (performance audit 2026-12-19). Swipe-to-delete went
        // with the List: removal stays on the row button and in the
        // context menu of both presentations.
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PTLSpacing.md) {
                controlsCard
                if let cardTraderError = viewModel.cardTraderErrorMessage {
                    errorBanner(cardTraderError, systemImage: "storefront")
                }
                if let errorMessage = viewModel.errorMessage {
                    errorBanner(errorMessage, systemImage: "exclamationmark.triangle")
                }
                if viewModel.items.isEmpty {
                    PTLStateView(PTLStateContent(
                        kind: .empty, title: L10n.PriceWatch.title,
                        message: L10n.PriceWatch.empty, systemImage: "tag"
                    ))
                    .frame(maxWidth: .infinity)
                }
                LazyVGrid(
                    columns: layout == .grid
                        ? PTLCollectionLayout.gridColumns
                        : [GridItem(.flexible())],
                    spacing: layout == .grid ? PTLSpacing.sm : PTLSpacing.md
                ) {
                    ForEach(viewModel.items) { item in
                        itemCell(item)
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
        .sheet(item: $openedItem) { item in
            NavigationStack {
                List {
                    PriceWatchRowView(viewModel: viewModel, item: item)
                }
                .navigationTitle(item.cardName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.Common.done) { openedItem = nil }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .onChange(of: viewModel.items.map(\.variantID)) { _, variantIDs in
            if let openedItem, !variantIDs.contains(openedItem.variantID) {
                self.openedItem = nil
            }
        }
        .task { await viewModel.load() }
    }

    /// The former first List section, as a card: notification toggle,
    /// refresh and the scope note that was the section footer.
    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Toggle(L10n.PriceWatch.notifications, isOn: notificationsBinding)
            Text(L10n.PriceWatch.notificationsHint)
                .font(.footnote)
                .foregroundStyle(PTLColors.secondaryText)
            Divider()
            Button {
                Task { await viewModel.refreshPrices() }
            } label: {
                if viewModel.isRefreshing {
                    ProgressView()
                } else {
                    Label(L10n.PriceWatch.refresh, systemImage: "arrow.clockwise")
                }
            }
            .disabled(viewModel.isRefreshing || viewModel.items.isEmpty)
            Text(L10n.PriceWatch.scope)
                .font(.footnote)
                .foregroundStyle(PTLColors.secondaryText)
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
            .foregroundStyle(PTLColors.warning)
            .padding(PTLSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                appTheme.palette.surface,
                in: RoundedRectangle(cornerRadius: appTheme.cornerRadius)
            )
    }

    @ViewBuilder
    private func itemCell(_ item: PriceWatchItem) -> some View {
        if layout == .grid {
            PriceWatchGridCell(
                item: item,
                cachedPriceEUR: viewModel.cachedPriceEUR(for: item),
                cardTraderPriceEUR: viewModel.cardTraderQuote(for: item)?
                    .minimumZeroPriceEUR,
                isBelowThreshold: viewModel.isBelowThreshold(item)
                    || viewModel.isCardTraderBelowThreshold(item),
                onOpen: { openedItem = item },
                onRemove: { Task { await viewModel.remove(item) } }
            )
        } else {
            PriceWatchRowView(viewModel: viewModel, item: item)
                .padding(PTLSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    appTheme.palette.surface,
                    in: RoundedRectangle(cornerRadius: appTheme.cornerRadius)
                )
                .contextMenu {
                    Button(role: .destructive) {
                        Task { await viewModel.remove(item) }
                    } label: {
                        Label(L10n.PriceWatch.remove, systemImage: "trash")
                    }
                }
        }
    }

    private var notificationsBinding: Binding<Bool> {
        Binding(
            get: { viewModel.notificationsEnabled },
            set: { enabled in Task { await viewModel.setNotificationsEnabled(enabled) } }
        )
    }
}

private struct PriceWatchRowView: View {
    let viewModel: PriceWatchViewModel
    let item: PriceWatchItem

    @State private var thresholdText: String

    init(viewModel: PriceWatchViewModel, item: PriceWatchItem) {
        self.viewModel = viewModel
        self.item = item
        _thresholdText = State(initialValue: item.thresholdEUR.formatted(.number.precision(.fractionLength(2))))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.cardName).font(.headline)
                    Text(verbatim: "\(item.setCode.uppercased()) \(item.collectorNumber)")
                        .font(.caption)
                        .foregroundStyle(PTLColors.secondaryText)
                }
                Spacer()
                if viewModel.isBelowThreshold(item) {
                    Label(L10n.PriceWatch.belowThreshold, systemImage: "arrow.down.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(PTLColors.success)
                }
            }
            if let price = viewModel.cachedPriceEUR(for: item) {
                Text(L10n.PriceWatch.cachedPrice(price.formatted(.currency(code: "EUR"))))
                    .font(.subheadline)
            } else {
                Text(L10n.PriceWatch.noCachedPrice)
                    .font(.footnote)
                    .foregroundStyle(PTLColors.secondaryText)
            }
            cardTraderRow
            HStack {
                TextField(L10n.PriceWatch.threshold, text: $thresholdText)
                    .keyboardType(.decimalPad)
                Button(L10n.Common.done) {
                    let normalized = thresholdText.replacingOccurrences(of: ",", with: ".")
                    if let value = Double(normalized) {
                        Task { await viewModel.updateThreshold(value, for: item) }
                    }
                }
            }
            HStack(spacing: PTLSpacing.md) {
                ForEach(MarketplaceSearch.allCases, id: \.self) { marketplace in
                    if let url = marketplace.searchURL(cardName: item.cardName) {
                        Link(marketplace.displayName, destination: url)
                            .font(.footnote.weight(.medium))
                    }
                }
                Spacer()
                Button(role: .destructive) {
                    Task { await viewModel.remove(item) }
                } label: {
                    Text(L10n.PriceWatch.remove).font(.footnote)
                }
            }
        }
        .padding(.vertical, 2)
    }
    @ViewBuilder
    private var cardTraderRow: some View {
        if let quote = viewModel.cardTraderQuote(for: item),
           let minimum = quote.minimumZeroPriceEUR {
            HStack(spacing: PTLSpacing.sm) {
                Text(
                    L10n.CardTrader.watchPrice(
                        minimum.formatted(.currency(code: "EUR"))
                    )
                )
                .font(.subheadline)
                if viewModel.isCardTraderBelowThreshold(item) {
                    Label(
                        L10n.CardTrader.watchBelowThreshold,
                        systemImage: "arrow.down.circle.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PTLColors.success)
                }
            }
            Text(L10n.CardTrader.quoteCacheNote)
                .font(.caption2)
                .foregroundStyle(PTLColors.secondaryText)
        } else if viewModel.cardTraderNeedsConfirmation(item) {
            CardTraderQuoteView(
                outcome: viewModel.cardTraderOutcomes[item.variantID],
                isLoading: false,
                errorMessage: nil,
                onRefresh: {},
                onConfirm: { candidate, reference in
                    await viewModel.confirmCardTraderMapping(
                        candidate: candidate, reference: reference
                    )
                }
            )
        } else if viewModel.cardTraderMappingNotFound(item) {
            Text(L10n.CardTrader.mappingNotFound)
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
        }
    }

}

/// Add-to-watchlist control for Card Detail's pricing section.
struct PriceWatchAddSection: View {
    @Environment(\.priceWatchRepository) private var repository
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
                    .foregroundStyle(PTLColors.success)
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
                        .foregroundStyle(PTLColors.success)
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(PTLColors.warning)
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
