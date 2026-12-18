import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct CollectionFilterBar: View {
    let selectedCardType: CardType?
    let selectedTags: Set<CompetitiveTag>
    let onSelectCardType: (CardType?) -> Void
    let onToggleTag: (CompetitiveTag) -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.md) {
            filterSection(title: "Tipo carta") {
                HStack(spacing: PTLSpacing.xs) {
                    PTLChip(
                        title: "Tutte",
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
                        title: "Trainer",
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

            filterSection(title: "Trainer") {
                HStack(spacing: PTLSpacing.xs) {
                    tagChip(title: "Aiuto", tag: .supporter)
                    tagChip(title: "Strumento", tag: .item)
                    tagChip(title: "Stadio", tag: .stadium)
                    tagChip(title: "Oggetto Pokémon", tag: .tool)
                }
            }

            filterSection(title: "Gioco") {
                HStack(spacing: PTLSpacing.xs) {
                    tagChip(title: "Abilità", tag: .hasAbility)
                    tagChip(title: "Mosse", tag: .hasAttack)
                    tagChip(title: "Danno alto", tag: .highDamage)
                    tagChip(title: "Ritirata 0", tag: .freeRetreat)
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
                .foregroundStyle(PTLColors.secondaryText)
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
