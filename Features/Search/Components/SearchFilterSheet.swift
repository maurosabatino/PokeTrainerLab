import SwiftUI
import PokeTrainerLabDomain

struct SearchFilterSheet: View {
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
                        title: "Filtri",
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
            .background(PTLColors.appBackground)
            .navigationTitle("Filtri")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if activeFiltersCount > 0 {
                        Button("Reset") { onResetFilters() }
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fine") { dismiss() }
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
                .foregroundStyle(PTLColors.secondaryText)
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
            return "Raffina per tipo carta, trainer e caratteristiche di gioco."
        }

        return activeFiltersCount == 1
            ? "1 filtro attivo"
            : "\(activeFiltersCount) filtri attivi"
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
