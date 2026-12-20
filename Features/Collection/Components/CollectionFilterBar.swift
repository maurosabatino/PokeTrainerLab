import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct CollectionFilterBar: View {
    @Environment(\.appTheme) private var appTheme
    let selectedCardType: CardType?
    let selectedTags: Set<CompetitiveTag>
    let onSelectCardType: (CardType?) -> Void
    let onToggleTag: (CompetitiveTag) -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            filterSection(title: L10n.Collection.filterCardType) {
                HStack(spacing: PTLSpacing.xs) {
                    PTLChip(
                        title: L10n.Collection.filterAll,
                        isSelected: selectedCardType == nil
                    ) {
                        onSelectCardType(nil)
                    }

                    PTLChip(
                        title: "Pokémon",
                        isSelected: selectedCardType == .pokemon
                    ) {
                        onSelectCardType(.pokemon)
                    }

                    PTLChip(
                        title: L10n.Collection.filterTrainer,
                        isSelected: selectedCardType == .trainer
                    ) {
                        onSelectCardType(.trainer)
                    }

                    PTLChip(
                        title: "Energy",
                        isSelected: selectedCardType == .energy
                    ) {
                        onSelectCardType(.energy)
                    }
                }
            }

            filterSection(title: L10n.Collection.filterTrainer) {
                HStack(spacing: PTLSpacing.xs) {
                    tagChip(title: L10n.Collection.filterSupporter, tag: .supporter)
                    tagChip(title: L10n.Collection.filterItem, tag: .item)
                    tagChip(title: L10n.Collection.filterStadium, tag: .stadium)
                    tagChip(title: L10n.Collection.filterTool, tag: .tool)
                }
            }

            filterSection(title: L10n.Collection.filterGameplay) {
                HStack(spacing: PTLSpacing.xs) {
                    tagChip(title: L10n.Collection.filterAbility, tag: .hasAbility)
                    tagChip(title: L10n.Collection.filterAttacks, tag: .hasAttack)
                    tagChip(title: L10n.Collection.filterHighDamage, tag: .highDamage)
                    tagChip(title: L10n.Collection.filterFreeRetreat, tag: .freeRetreat)
                }
            }
        }
    }

    private func filterSection(
        title: String,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(appTheme.palette.textSecondary)
                .textCase(.uppercase)

            ScrollView(.horizontal, showsIndicators: false) {
                content()
                    .padding(.trailing, PTLSpacing.md)
            }
        }
    }

    private func tagChip(
        title: String,
        tag: CompetitiveTag
    ) -> some View {
        PTLChip(
            title: title,
            isSelected: selectedTags.contains(tag)
        ) {
            onToggleTag(tag)
        }
    }
}

#Preview {
    CollectionFilterBar(
        selectedCardType: .pokemon,
        selectedTags: [.hasAbility],
        onSelectCardType: { _ in },
        onToggleTag: { _ in },
        onReset: {}
    )
    .padding()
}
