import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct ExpansionViewOptionsSheet: View {
    @Environment(\.appTheme) private var appTheme
    let selectedDisplayMode: CollectionDisplayMode
    let selectedSortMode: ExpansionSortMode
    let activeFiltersCount: Int
    let selectedCardType: CardType?
    let selectedTags: Set<CompetitiveTag>
    @Binding var ownershipFilter: ExpansionOwnershipFilter
    var ownershipCounts: [ExpansionOwnershipFilter: Int] = [:]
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
                    filtersSection
                    viewSection
                    sortSection
                    competitiveSection
                }
                .padding(.horizontal, PTLSpacing.md)
                .padding(.top, PTLSpacing.sm)
                .padding(.bottom, PTLSpacing.xl)
            }
            .background(appTheme.palette.background)
            .navigationTitle(L10n.Common.view)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    resetButton
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("expansion.filters.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private var resetButton: some View {
        if activeFiltersCount > 0 {
            Button(L10n.Common.reset) {
                onResetFilters()
            }
        }
    }

    private var viewSection: some View {
        PTLSettingsSectionCard(
            systemImage: "eye",
            title: L10n.Common.view,
            subtitle: L10n.Collection.optionsViewSubtitle
        ) {
            Picker(
                L10n.Common.view,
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
            title: L10n.Collection.sort,
            subtitle: L10n.Collection.optionsSortSubtitle
        ) {
            Picker(
                L10n.Collection.sort,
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
            title: L10n.Common.filters,
            subtitle: filtersSubtitle
        ) {
            Picker(L10n.Collection.Expansion.OwnershipFilter.accessibility, selection: $ownershipFilter) {
                ForEach(ExpansionOwnershipFilter.allCases, id: \.self) { filter in
                    Text(verbatim: ownershipLabel(filter)).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("expansion.filters.ownership")

            CollectionFilterBar(
                selectedCardType: selectedCardType,
                selectedTags: selectedTags,
                onSelectCardType: onSelectCardType,
                onToggleTag: onToggleTag,
                onReset: onResetFilters
            )
        }
    }

    private func ownershipLabel(_ filter: ExpansionOwnershipFilter) -> String {
        guard let count = ownershipCounts[filter] else { return filter.label }
        return "\(filter.label) \(count)"
    }

    private var filtersSubtitle: String {
        guard activeFiltersCount > 0 else {
            return L10n.Collection.optionsFiltersSubtitle
        }

        if activeFiltersCount == 1 {
            return L10n.Collection.optionsActiveFilter
        }

        return L10n.Collection.optionsActiveFilters(activeFiltersCount)
    }
}

#Preview {
    ExpansionViewOptionsSheet(
        selectedDisplayMode: .regular,
        selectedSortMode: .collectorNumber,
        activeFiltersCount: 2,
        selectedCardType: .pokemon,
        selectedTags: [.hasAbility],
        ownershipFilter: .constant(.all),
        onSelectDisplayMode: { _ in },
        onSelectSortMode: { _ in },
        onSelectCardType: { _ in },
        onToggleTag: { _ in },
        onResetFilters: {}
    )
}
