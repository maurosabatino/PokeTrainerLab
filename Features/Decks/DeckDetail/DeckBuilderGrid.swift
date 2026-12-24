import PokeTrainerLabDesignSystem
import PokeTrainerLabDomain
import SwiftUI

struct DeckBuilderGridRow: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize

    let cards: [DeckCard]
    let columnCount: Int
    let viewModel: DeckDetailViewModel
    let replaceCard: (DeckCard) -> Void
    let openCard: (PokemonCard) -> Void

    var body: some View {
        // List measures and scrolls individual rows instead of estimating
        // an entire section-sized nested lazy grid as a single row.
        HStack(alignment: .top, spacing: PTLSpacing.sm) {
            ForEach(cards) { deckCard in
                tile(deckCard)
            }
            ForEach(0 ..< max(0, columnCount - cards.count), id: \.self) { _ in
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 0)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, PTLSpacing.xs)
        .listRowInsets(EdgeInsets(top: 0, leading: PTLSpacing.screen, bottom: 0, trailing: PTLSpacing.screen))
        .listRowBackground(theme.palette.background)
        .listRowSeparator(.hidden)
    }

    private func tile(_ deckCard: DeckCard) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            galleryCard(deckCard)
                .overlay(alignment: .topTrailing) {
                    if viewModel.isEditing {
                        Button { replaceCard(deckCard) } label: {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(theme.palette.textPrimary)
                                .frame(width: 30, height: 30)
                                .glassEffect(.regular.interactive(), in: Circle())
                                .frame(width: 44, height: 44, alignment: .topTrailing)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(2)
                        .accessibilityLabel(L10n.Decks.Builder.replacePrinting)
                        .accessibilityIdentifier("decks.builder.replace.\(deckCard.variantID)")
                    }
                }
            if viewModel.isEditing {
                quantityStepper(deckCard)
            } else {
                Text(deckCard.quantity, format: .number)
                    .font(.subheadline.monospacedDigit())
                    .accessibilityLabel(L10n.Decks.Builder.inDeck)
            }
            availability(deckCard)
            let alternatives = viewModel.alternativePrintings(for: deckCard)
            if !alternatives.isEmpty {
                DisclosureGroup(L10n.Decks.Detail.alternativePrintingsHeader) {
                    AlternativePrintingsView(alternatives: alternatives, showsHeading: false)
                }
                .font(.caption2)
                .foregroundStyle(theme.palette.accentText)
                .accessibilityIdentifier("decks.builder.alternatives.\(deckCard.variantID)")
            }
            DeckCardLegalityBadge(
                isIllegal: viewModel.isIllegalInCurrentFormat(deckCard),
                rotationRisk: viewModel.rotationWarningIDs.contains(deckCard.variantID)
            )
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contextMenu {
            if let card = viewModel.cardsByVariantID[deckCard.variantID] {
                Button {
                    openCard(card)
                } label: {
                    Label(L10n.Decks.Builder.openCard, systemImage: "rectangle")
                }
            }
            if viewModel.isEditing {
                Button(role: .destructive) {
                    Task { await viewModel.removeCard(deckCard) }
                } label: {
                    Label(L10n.Decks.Builder.removeCard, systemImage: "trash")
                }
                .disabled(viewModel.isSavingEdit)
            }
        }
    }

    @ViewBuilder
    private func galleryCard(_ deckCard: DeckCard) -> some View {
        if let card = viewModel.cardsByVariantID[deckCard.variantID] {
            Button {
                openCard(card)
            } label: {
                VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                    Color.clear
                        .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
                        .overlay {
                            CardThumbnailImageView(card: card)
                        }
                        .accessibilityHidden(true)
                    galleryTitle(deckCard)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Image(systemName: "rectangle.stack")
                    .font(.title2)
                    .foregroundStyle(theme.palette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(PTLCardGridLayout.artworkAspectRatio, contentMode: .fit)
                    .background(theme.palette.surfaceMuted, in: RoundedRectangle(cornerRadius: theme.gridCardRadius))
                    .accessibilityHidden(true)
                galleryTitle(deckCard)
            }
        }
    }

    private func galleryTitle(_ deckCard: DeckCard) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(viewModel.cardName(deckCard))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.palette.textPrimary)
                .lineLimit(textSize.isAccessibilitySize ? nil : 2)
            if let card = viewModel.cardsByVariantID[deckCard.variantID] {
                Text(verbatim: "\(card.setAbbreviation) \(card.collectorNumber.numerator)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(theme.palette.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("decks.builder.card.\(deckCard.variantID)")
    }

    private func quantityStepper(_ deckCard: DeckCard) -> some View {
        HStack(spacing: 0) {
            quantityButton(deckCard, isIncrement: false)
            Text(deckCard.quantity, format: .number)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(theme.palette.textPrimary)
                .fixedSize()
                .accessibilityLabel(L10n.Decks.Builder.inDeck)
            quantityButton(deckCard, isIncrement: true)
        }
        .frame(maxWidth: .infinity)
        .background(theme.palette.surfaceMuted, in: Capsule())
    }

    private func quantityButton(_ deckCard: DeckCard, isIncrement: Bool) -> some View {
        let disabled = viewModel.isSavingEdit || (isIncrement && !viewModel.canIncrement(deckCard))
        return Button {
            Task {
                if isIncrement {
                    await viewModel.increment(deckCard)
                } else {
                    await viewModel.decrement(deckCard)
                }
            }
        } label: {
            Image(systemName: isIncrement ? "plus" : "minus")
                .font(.subheadline.weight(.semibold))
                .frame(minWidth: 44, minHeight: 44)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(disabled ? theme.palette.textSecondary : theme.palette.accentText)
        .disabled(disabled)
        .accessibilityLabel(isIncrement ? L10n.Decks.Builder.increaseQuantity : L10n.Decks.Builder.decreaseQuantity)
        .accessibilityHint(viewModel.cardName(deckCard))
        .accessibilityIdentifier("decks.builder.\(isIncrement ? "increase" : "decrease").\(deckCard.variantID)")
    }

    @ViewBuilder
    private func availability(_ deckCard: DeckCard) -> some View {
        if let copies = viewModel.ownedCopies(for: deckCard.variantID) {
            Text(L10n.Decks.Builder.ownedPrinting(copies))
                .font(.caption2)
                .foregroundStyle(theme.palette.textSecondary)
            if viewModel.missingDeckLimitIDs.contains(deckCard.deckLimitID) {
                Label(L10n.Collection.Expansion.OwnershipFilter.missing, systemImage: "exclamationmark.circle")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(theme.palette.warning)
            }
        }
    }
}
