import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

extension CardDetailView {
    // MARK: - Confronto

    func comparisonSheet(initial: PokemonCard) -> some View {
        let alternate = comparisonSelection ?? initial
        return NavigationStack {
            ScrollView {
                if let current = viewModel.card {
                    VStack(alignment: .leading, spacing: PTLSpacing.xl) {
                        LazyVGrid(
                            columns: comparisonColumns,
                            alignment: .leading,
                            spacing: PTLSpacing.lg
                        ) {
                            comparedPrinting(current)
                            comparedPrinting(alternate)
                        }
                        Picker(L10n.CardDetail.printings, selection: Binding(
                            get: { comparisonSelection ?? initial },
                            set: { comparisonSelection = $0 }
                        )) {
                            ForEach(viewModel.lensPrintings.filter { $0.identity.variantID != current.identity.variantID },
                                    id: \.identity.variantID) { printing in
                                Text(printingLabel(printing)).tag(printing)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    .padding(PTLSpacing.lg)
                    .frame(maxWidth: 700)
                    .frame(maxWidth: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                    viewModel.selectPrinting(alternate)
                    comparisonRequest = nil
                } label: {
                    Text(L10n.CardDetail.lensOpenPrinting)
                        .foregroundStyle(appTheme.palette.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("cardLens.openComparedPrinting")
                .padding(PTLSpacing.md)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
                .background(appTheme.palette.surface)
                .overlay(alignment: .top) { Divider() }
            }
            .background(appTheme.palette.background)
            .navigationTitle(L10n.CardDetail.lensCompare)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.close) { comparisonRequest = nil }
                }
            }
        }
        .accessibilityIdentifier("cardLens.comparison")
    }

    private var comparisonColumns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(minimum: 0), spacing: PTLSpacing.md, alignment: .top),
            count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
        )
    }

    private func comparedPrinting(_ card: PokemonCard) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            CardThumbnailImageView(card: card, bucket: .detail)
                .aspectRatio(5.0 / 7.0, contentMode: .fit)
                .frame(maxWidth: 220)
                .ptlShadow(.card)
            Text(card.collectorNumber.full).font(.headline.monospacedDigit())
            Text(printingLabel(card, includeNumber: false))
                .font(.footnote)
                .foregroundStyle(appTheme.palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func printingLabel(_ card: PokemonCard, includeNumber: Bool = true) -> String {
        [card.setAbbreviation, includeNumber ? card.collectorNumber.full : nil, card.rarity?.italianName, card.foil?.italianTypeName]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

}
