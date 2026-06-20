import SwiftUI
import PokeTrainerLabDomain

struct SearchFilterSheet: View {
    let activeFiltersCount: Int
    let selectedCardType: CardType?
    let selectedTags: Set<CompetitiveTag>
    let onSelectCardType: (CardType?) -> Void
    let onToggleTag: (CompetitiveTag) -> Void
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
                        CollectionFilterBar(
                            selectedCardType: selectedCardType,
                            selectedTags: selectedTags,
                            onSelectCardType: onSelectCardType,
                            onToggleTag: onToggleTag,
                            onReset: onResetFilters
                        )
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

    private var filtersSubtitle: String {
        guard activeFiltersCount > 0 else {
            return "Raffina per tipo carta, trainer e caratteristiche di gioco."
        }

        return activeFiltersCount == 1
            ? "1 filtro attivo"
            : "\(activeFiltersCount) filtri attivi"
    }
}
