import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct SearchFilterSheet: View {
    @Environment(\.appTheme) private var appTheme
    let activeFiltersCount: Int
    let selectedCardType: CardType?
    let selectedTags: Set<CompetitiveTag>
    let selectedFormatFilter: CardFormatFilter
    let onSelectCardType: (CardType?) -> Void
    let onToggleTag: (CompetitiveTag) -> Void
    let onSelectFormatFilter: (CardFormatFilter) -> Void
    let onResetFilters: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    PTLSettingsSectionCard(
                        systemImage: "line.3.horizontal.decrease",
                        title: L10n.Search.Filters.title,
                        subtitle: filtersSubtitle
                    ) {
                        VStack(alignment: .leading, spacing: PTLSpacing.md) {
                            formatFilterSection

                            CollectionFilterBar(
                                selectedCardType: selectedCardType,
                                selectedTags: selectedTags,
                                onSelectCardType: onSelectCardType,
                                onToggleTag: onToggleTag,
                                onReset: onResetFilters
                            )
                        }
                    }
                }
                .padding(.horizontal, PTLSpacing.md)
                .padding(.top, PTLSpacing.sm)
                .padding(.bottom, PTLSpacing.xl)
            }
            .background(appTheme.palette.background)
            .navigationTitle(L10n.Search.Filters.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if activeFiltersCount > 0 {
                        Button(L10n.Common.reset) { onResetFilters() }
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    private var formatFilterSection: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Text(L10n.Search.formatTitle)
                .font(.caption.weight(.bold))
                .foregroundStyle(appTheme.palette.textSecondary)
                .textCase(.uppercase)

            HStack(spacing: PTLSpacing.xs) {
                formatChip(title: L10n.Search.formatAll, formatFilter: .all)
                formatChip(title: L10n.Search.formatStandard, formatFilter: .standard)
                formatChip(title: L10n.Search.formatExpanded, formatFilter: .expanded)
            }
        }
    }

    private func formatChip(title: String, formatFilter: CardFormatFilter) -> some View {
        PTLChip(
            title: title,
            isSelected: selectedFormatFilter == formatFilter
        ) {
            onSelectFormatFilter(formatFilter)
        }
    }

    private var filtersSubtitle: String {
        guard activeFiltersCount > 0 else {
            return L10n.Search.Filters.subtitle
        }

        return L10n.Search.Filters.active(activeFiltersCount)
    }
}

#Preview {
    SearchFilterSheet(
        activeFiltersCount: 1,
        selectedCardType: nil,
        selectedTags: [],
        selectedFormatFilter: .standard,
        onSelectCardType: { _ in },
        onToggleTag: { _ in },
        onSelectFormatFilter: { _ in },
        onResetFilters: {}
    )
}
