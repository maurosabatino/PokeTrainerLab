import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

extension ExpansionView {
    @ToolbarContentBuilder
    var navigationToolbar: some ToolbarContent {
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
                .accessibilityIdentifier("expansion.filters.open")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                AppOverflowMenu {
                    Button {
                        isPresentationSheetPresented = true
                    } label: {
                        Label(L10n.Common.view, systemImage: "square.grid.2x2")
                    }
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
                    if viewModel.canShowStats {
                        Button {
                            statsRoute = viewModel.makeStatsRoute()
                        } label: {
                            Label(
                                L10n.Collection.Expansion.Stats.title,
                                systemImage: "chart.bar"
                            )
                        }
                        .accessibilityIdentifier("expansion.openStats")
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
    var selectionToolbar: some ToolbarContent {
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
    var watchlistToolbar: some ToolbarContent {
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
}
