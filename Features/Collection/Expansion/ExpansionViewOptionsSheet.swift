import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct ExpansionViewOptionsSheet: View {
    let selectedDisplayMode: CollectionDisplayMode
    let selectedSortMode: ExpansionSortMode
    let activeFiltersCount: Int
    let selectedCardType: CardType?
    let selectedTags: Set<CompetitiveTag>
    let onSelectDisplayMode: (CollectionDisplayMode) -> Void
    let onSelectSortMode: (ExpansionSortMode) -> Void
    let onSelectCardType: (CardType?) -> Void
    let onToggleTag: (CompetitiveTag) -> Void
    var competitiveOnly: Bool = false
    var onSetCompetitiveOnly: (Bool) -> Void = { _ in }
    let onResetFilters: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                    viewSection
                    sortSection
                    competitiveSection
                    filtersSection
                }
                .padding(.horizontal, PTLSpacing.md)
                .padding(.top, PTLSpacing.sm)
                .padding(.bottom, PTLSpacing.xl)
            }
            .background(PTLColors.appBackground)
            .navigationTitle("Vista")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    resetButton
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fine") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private var resetButton: some View {
        if activeFiltersCount > 0 {
            Button("Reset") {
                onResetFilters()
            }
        }
    }

    private var viewSection: some View {
        PTLSettingsSectionCard(
            systemImage: "eye",
            title: "Vista",
            subtitle: "Scegli come leggere il raccoglitore di questa espansione."
        ) {
            Picker(
                "Vista",
                selection: Binding(
                    get: { selectedDisplayMode },
                    set: { onSelectDisplayMode($0) }
                )
            ) {
                ForEach(CollectionDisplayMode.allCases, id: \.self) { mode in
                    Text(mode.title)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var sortSection: some View {
        PTLSettingsSectionCard(
            systemImage: "list.bullet",
            title: "Ordinamento",
            subtitle: "Scegli come ordinare le carte nella griglia."
        ) {
            Picker(
                "Ordinamento",
                selection: Binding(
                    get: { selectedSortMode },
                    set: { onSelectSortMode($0) }
                )
            ) {
                ForEach(ExpansionSortMode.allCases, id: \.self) { mode in
                    Text(mode.title)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var competitiveSection: some View {
        PTLSettingsSectionCard(
            systemImage: "square.stack.3d.up",
            title: L10n.Collection.Expansion.competitiveTitle,
            subtitle: L10n.Collection.Expansion.competitiveSubtitle
        ) {
            Toggle(
                L10n.Collection.Expansion.competitiveOnly,
                isOn: Binding(
                    get: { competitiveOnly },
                    set: { onSetCompetitiveOnly($0) }
                )
            )
        }
    }

    private var filtersSection: some View {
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

    private var filtersSubtitle: String {
        guard activeFiltersCount > 0 else {
            return "Raffina per tipo carta, trainer e caratteristiche di gioco."
        }

        if activeFiltersCount == 1 {
            return "1 filtro attivo"
        }

        return "\(activeFiltersCount) filtri attivi"
    }
}

#Preview {
    ExpansionViewOptionsSheet(
        selectedDisplayMode: .regular,
        selectedSortMode: .collectorNumber,
        activeFiltersCount: 2,
        selectedCardType: .pokemon,
        selectedTags: [.hasAbility],
        onSelectDisplayMode: { _ in },
        onSelectSortMode: { _ in },
        onSelectCardType: { _ in },
        onToggleTag: { _ in },
        onResetFilters: {}
    )
}
