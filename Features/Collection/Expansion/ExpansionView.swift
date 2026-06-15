import SwiftUI

struct ExpansionView: View {
    @State private var viewModel: ExpansionViewModel
    @State private var isViewOptionsPresented = false

    private let columns = [
        GridItem(.adaptive(minimum: 108), spacing: PTLSpacing.md)
    ]

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let preferencesStore: ExpansionViewPreferencesStore?
    private let cardSyncCoordinator: CardSyncCoordinator?
    private let logger: AppLogger?

    init(
        set: CardSet,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        preferencesStore: ExpansionViewPreferencesStore? = nil,
        cardSyncCoordinator: CardSyncCoordinator? = nil,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.preferencesStore = preferencesStore
        self.cardSyncCoordinator = cardSyncCoordinator
        self.logger = logger

        _viewModel = State(
            initialValue: ExpansionViewModel(
                set: set,
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                preferencesStore: preferencesStore,
                logger: logger
            )
        )
    }

    var body: some View {
        content
            .navigationTitle(viewModel.set.abbreviation)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: Bindable(viewModel).searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Cerca carte, mosse, abilità..."
            )
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if viewModel.isSelectionModeEnabled {
                        Button("Annulla") {
                            viewModel.exitSelectionMode()
                        }
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    if viewModel.isSelectionModeEnabled {
                        Text(viewModel.selectedSlotIDs.count, format: .number)
                            .font(.headline)
                            .foregroundStyle(PTLColors.secondaryText)
                    } else {
                        HStack(spacing: PTLSpacing.md) {
                            Button {
                                viewModel.enterSelectionMode()
                            } label: {
                                Image(systemName: "checkmark.circle")
                            }
                            .accessibilityLabel(L10n.Collection.selectCardsAccessibility)

                            Button {
                                isViewOptionsPresented = true
                            } label: {
                                viewOptionsToolbarIcon
                            }
                            .accessibilityLabel(L10n.Collection.viewOptionsAccessibility)
                        }
                    }
                }
            }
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
                    onResetFilters: viewModel.resetFilters
                )
            }
            .safeAreaInset(edge: .bottom) {
                if viewModel.isSelectionModeEnabled {
                    ExpansionSelectionActionBar(
                        selectedCount: viewModel.selectedSlotIDs.count,
                        isApplying: viewModel.isApplyingBulkOwnership
                    ) {
                        Task { [weak viewModel] in
                            await viewModel?.addSelectedSlotsToCollection()
                        }
                    }
                }
            }
            .task {
                await viewModel.load()
                await viewModel.refreshOwnership()
            }
            .task(id: cardSyncCoordinator?.downloadedSetCodes.contains(viewModel.set.code)) {
                guard cardSyncCoordinator?.downloadedSetCodes.contains(viewModel.set.code) == true else { return }
                await viewModel.load()
            }
    }

    private var viewOptionsToolbarIcon: some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: viewModel
                .activeFiltersCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .font(.title3)
                .foregroundStyle(viewModel.activeFiltersCount > 0 ? PTLColors.accent : PTLColors.primaryText)

            if viewModel.activeFiltersCount > 0 {
                Text(viewModel.activeFiltersCount, format: .number)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 16, height: 16)
                    .background(PTLColors.accent)
                    .clipShape(Circle())
                    .offset(x: 7, y: -7)
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                expansionHeader
                bodyContent
            }
            .padding()
        }
        .background(PTLColors.appBackground)
    }

    @ViewBuilder
    private var bodyContent: some View {
        if viewModel.isLoading, viewModel.filteredSlots.isEmpty {
            PTLCardSkeletonGrid()
                .padding(.top, PTLSpacing.xs)
        } else if let errorMessage = viewModel.errorMessage,
                  viewModel.filteredSlots.isEmpty
        {
            ContentUnavailableView(
                "Non riesco a caricare l'espansione",
                systemImage: "wifi.exclamationmark",
                description: Text(errorMessage)
            )
            .padding(.top, PTLSpacing.lg)
        } else if viewModel.filteredSlots.isEmpty, cardSyncCoordinator?.isRunning == true {
            downloadingPlaceholder
        } else if viewModel.filteredSlots.isEmpty {
            ContentUnavailableView(
                "Nessuna carta trovata",
                systemImage: "magnifyingglass",
                description: Text(verbatim: "Prova a modificare ricerca o filtri.")
            )
            .padding(.top, PTLSpacing.lg)
        } else {
            cardsGrid
        }
    }

    private var downloadingPlaceholder: some View {
        VStack(spacing: PTLSpacing.md) {
            PTLInlineLoadingText(text: "Carte in download...")
            if let progress = cardSyncCoordinator?.progress {
                ProgressView(value: progress.fraction)
                    .tint(PTLColors.accent)
                    .frame(maxWidth: 280)
                Text(verbatim: "\(progress.completedSets)/\(progress.totalSets) set")
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, PTLSpacing.lg)
    }

    private var expansionHeader: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            PTLExpansionHeaderCard(
                title: viewModel.set.name,
                abbreviation: viewModel.set.abbreviation,
                recordsCount: viewModel.set.recordsCount,
                logoURL: viewModel.set.logoURL.flatMap { URL(string: $0) },
                symbolURL: viewModel.set.symbolURL.flatMap { URL(string: $0) }
            )

            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Text(summaryText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PTLColors.primaryText)

                if viewModel.isLoading, !viewModel.filteredSlots.isEmpty {
                    PTLInlineLoadingText(text: "Aggiornamento espansione...")
                        .padding(.top, PTLSpacing.xxs)
                }
            }
            .padding(.horizontal, PTLSpacing.xs)
        }
    }

    private var summaryText: String {
        if viewModel.isLoading, viewModel.filteredSlots.isEmpty {
            return "Preparazione carte..."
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

    private var cardsGrid: some View {
        LazyVGrid(columns: columns, spacing: PTLSpacing.lg) {
            ForEach(viewModel.filteredSlots) { slot in
                if viewModel.isSelectionModeEnabled {
                    Button {
                        viewModel.toggleSelection(slotID: slot.id)
                    } label: {
                        CollectionSlotThumbnailView(
                            slot: slot,
                            ownershipSummary: viewModel.slotOwnershipSummariesByID[slot.id],
                            isSelectionModeEnabled: true,
                            isSelected: viewModel.selectedSlotIDs.contains(slot.id)
                        )
                    }
                    .buttonStyle(.plain)
                } else {
                    NavigationLink {
                        CardDetailView(
                            cardID: slot.representativeCard.id,
                            variants: slot.variants,
                            cardRepository: cardRepository,
                            cardOwnershipRepository: cardOwnershipRepository,
                            logger: logger
                        )
                    } label: {
                        CollectionSlotThumbnailView(
                            slot: slot,
                            ownershipSummary: viewModel.slotOwnershipSummariesByID[slot.id]
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

#Preview("Light") {
    NavigationStack {
        ExpansionView(
            set: .preview,
            cardRepository: MockCardRepository()
        )
    }
}

#Preview("Dark") {
    NavigationStack {
        ExpansionView(
            set: .preview,
            cardRepository: MockCardRepository()
        )
    }
    .preferredColorScheme(.dark)
}

private extension CardSet {
    static let preview = CardSet(
        id: "me3_it-IT",
        code: "me3",
        name: "Megaevoluzione - Equilibrio Perfetto",
        abbreviation: "POR",
        language: CardLanguage.appDefault,
        recordsCount: 203,
        resourcePath: "v0.1.9.12/me3.it-IT.json",
        hash: "hash",
        logoURL: nil,
        symbolURL: nil,
        seriesID: "",
        sortOrder: 0
    )
}
