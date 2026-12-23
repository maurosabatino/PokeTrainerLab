import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem
import SwiftUI

extension CardDetailView {
    func reprintRail(card: PokemonCard) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    railTitle(L10n.CardDetail.reprints, count: viewModel.printingGroups.count)
                    Spacer()
                    comparisonButton(card: card)
                }
                VStack(alignment: .leading) {
                    railTitle(L10n.CardDetail.reprints, count: viewModel.printingGroups.count)
                    comparisonButton(card: card)
                }
            }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: PTLSpacing.md) {
                    ForEach(viewModel.printingGroups) { group in
                        reprintButton(group, isSelected: group.id == CardPrintingIdentity(card: card))
                    }
                }
                .padding(2)
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("cardLens.reprints")
        }
    }

    func variantRail(card: PokemonCard) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    variantRailHeading(card: card)
                    Spacer()
                    if viewModel.printingGroups.count == 1 { comparisonButton(card: card) }
                }
                VStack(alignment: .leading) {
                    variantRailHeading(card: card)
                    if viewModel.printingGroups.count == 1 { comparisonButton(card: card) }
                }
            }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: PTLSpacing.md) {
                    ForEach(viewModel.variants, id: \.identity.variantID) { printing in
                        lensPrintingButton(printing, isSelected: printing.identity.variantID == card.identity.variantID)
                    }
                }
                .padding(2)
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("cardLens.variants")
        }
    }

    private func railTitle(_ title: String, count: Int) -> some View {
        HStack(spacing: PTLSpacing.xs) {
            Text(title).font(.headline)
            Text(verbatim: String(count))
                .font(.caption.monospacedDigit())
                .foregroundStyle(appTheme.palette.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func variantRailHeading(card: PokemonCard) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            railTitle(L10n.CardDetail.fullscreenVariants, count: viewModel.variants.count)
            Text(verbatim: CardPrintingPresentation.identifier(for: card, short: true))
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    private func reprintButton(_ group: CardPrintingGroup, isSelected: Bool) -> some View {
        let printing = group.representativeCard
        let identifier = CardPrintingPresentation.identifier(for: printing, short: true)
        return Button {
            viewModel.selectReprint(group)
        } label: {
            VStack(spacing: PTLSpacing.xs) {
                CardThumbnailImageView(card: printing, bucket: .rowThumbnail)
                    .frame(width: 62, height: 86)
                    .padding(3)
                    .overlay {
                        RoundedRectangle(cornerRadius: 9)
                            .strokeBorder(isSelected ? appTheme.palette.accent : .clear, lineWidth: 2)
                    }
                Text(verbatim: identifier)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isSelected ? appTheme.palette.accentText : appTheme.palette.textPrimary)
                Text(L10n.MyCollection.variantsBadge(group.variants.count))
                    .font(.caption2)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(identifier), \(L10n.MyCollection.variantsBadge(group.variants.count))"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("cardLens.reprint.\(printing.identity.variantID)")
    }

    private func comparisonButton(card: PokemonCard) -> some View {
        Button {
            let printing = CardPrintingIdentity(card: card)
            guard let alternate = viewModel.printingGroups.first(where: { $0.id != printing })?.representativeCard
                ?? viewModel.variants.first(where: { $0.identity.variantID != card.identity.variantID }) else { return }
            comparisonSelection = nil
            comparisonRequest = CardComparisonRequest(printing: alternate)
        } label: {
            Label(L10n.CardDetail.lensCompare, systemImage: "rectangle.split.2x1")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .foregroundStyle(appTheme.palette.accentText)
        .accessibilityIdentifier("cardLens.compare")
    }

    private func lensPrintingButton(_ printing: PokemonCard, isSelected: Bool) -> some View {
        Button {
            viewModel.selectPrinting(printing)
        } label: {
            VStack(spacing: PTLSpacing.xs) {
                CardThumbnailImageView(card: printing, bucket: .rowThumbnail, showsVerifiedFinish: true)
                    .frame(width: 52, height: 72)
                    .padding(3)
                    .overlay {
                        RoundedRectangle(cornerRadius: 9)
                            .strokeBorder(isSelected ? appTheme.palette.accent : .clear, lineWidth: 2)
                    }
                let subtitle = CardPrintingPresentation.railSubtitle(for: printing, among: viewModel.variants)
                    ?? CardPrintingPresentation.railTitle(for: printing, among: viewModel.variants)
                Text(verbatim: subtitle.replacingOccurrences(of: " · ", with: "\n"))
                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? appTheme.palette.accentText : appTheme.palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 90)
                    .lineLimit(3, reservesSpace: true)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(CardPrintingPresentation.railTitle(for: printing, among: viewModel.lensPrintings))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("cardLens.printing.\(printing.identity.variantID)")
    }

}
