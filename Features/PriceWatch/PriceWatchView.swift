import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct PriceWatchView: View {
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
        List {
            Section {
                Toggle(L10n.PriceWatch.notifications, isOn: notificationsBinding)
                Text(L10n.PriceWatch.notificationsHint)
                    .font(.footnote)
                    .foregroundStyle(PTLColors.secondaryText)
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
            } footer: {
                Text(L10n.PriceWatch.scope)
            }
            if let cardTraderError = viewModel.cardTraderErrorMessage {
                Section {
                    Label(cardTraderError, systemImage: "storefront")
                        .foregroundStyle(PTLColors.warning)
                }
            }
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(PTLColors.warning)
                }
            }
            if viewModel.items.isEmpty {
                Section {
                    PTLStateView(PTLStateContent(
                        kind: .empty, title: L10n.PriceWatch.title,
                        message: L10n.PriceWatch.empty, systemImage: "tag"
                    ))
                }
            }
            if layout == .grid, !viewModel.items.isEmpty {
                Section {
                    LazyVGrid(columns: PTLCollectionLayout.gridColumns, spacing: PTLSpacing.sm) {
                        ForEach(viewModel.items) { item in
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
                        }
                    }
                    .padding(PTLSpacing.sm)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                }
            } else {
                ForEach(viewModel.items) { item in
                    PriceWatchRowView(viewModel: viewModel, item: item)
                }
                .onDelete { offsets in
                    let removed = offsets.map { viewModel.items[$0] }
                    Task { for item in removed { await viewModel.remove(item) } }
                }
            }
        }
        .navigationTitle(L10n.PriceWatch.title)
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
    @State private var saved = false
    @State private var errorMessage: String?

    let card: PokemonCard
    let logger: AppLogger?

    var body: some View {
        if let repository {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                HStack {
                    TextField(L10n.PriceWatch.threshold, text: $thresholdText)
                        .keyboardType(.decimalPad)
                    Button(L10n.PriceWatch.setThreshold) {
                        Task { await save(repository: repository) }
                    }
                    .disabled(thresholdText.isEmpty)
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
        }
    }

    private func save(repository: PriceWatchRepository) async {
        let normalized = thresholdText.replacingOccurrences(of: ",", with: ".")
        guard let threshold = Double(normalized), threshold.isFinite, threshold > 0 else {
            errorMessage = L10n.PriceWatch.invalidThreshold
            return
        }
        do {
            try await repository.save(PriceWatchItem(card: card, thresholdEUR: threshold))
            saved = true
            errorMessage = nil
        } catch {
            logger?.error("Failed saving price watch: \(error)")
            errorMessage = L10n.PriceWatch.loadError
        }
    }
}
