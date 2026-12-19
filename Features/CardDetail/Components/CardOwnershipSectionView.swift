import SwiftUI
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

struct CardOwnershipSectionView: View {
    let variants: [PokemonCard]
    let isUpdating: Bool
    let title: (PokemonCard) -> String
    let copiesCount: (PokemonCard) -> Int
    let onDecrement: (PokemonCard) -> Void
    let onIncrement: (PokemonCard) -> Void

    var body: some View {
        PTLSettingsSectionCard(
            systemImage: "tray.full",
            title: L10n.CardDetail.collection,
            subtitle: subtitle
        ) {
            VStack(spacing: PTLSpacing.xxs) {
                ForEach(variants) { variant in
                    CardOwnershipCounterRow(
                        title: title(variant),
                        copiesCount: copiesCount(variant),
                        isUpdating: isUpdating,
                        onDecrement: {
                            onDecrement(variant)
                        },
                        onIncrement: {
                            onIncrement(variant)
                        }
                    )
                }
            }
        }
    }

    private var subtitle: String {
        let totalCopies = variants.reduce(0) { partialResult, variant in
            partialResult + copiesCount(variant)
        }

        if totalCopies == 0 {
            return "Non possiedi ancora questa carta."
        }

        if totalCopies == 1 {
            return "Possiedi 1 copia tra le varianti disponibili."
        }

        return "Possiedi \(totalCopies) copie tra le varianti disponibili."
    }
}

#Preview {
    let card = TestPreviewFactory.card()

    CardOwnershipSectionView(
        variants: [card],
        isUpdating: false,
        title: { _ in "Regular" },
        copiesCount: { _ in 1 },
        onDecrement: { _ in },
        onIncrement: { _ in }
    )
    .padding()
}
