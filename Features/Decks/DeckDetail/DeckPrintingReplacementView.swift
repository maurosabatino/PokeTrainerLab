import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem
import SwiftUI

struct DeckPrintingReplacementView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let viewModel: DeckDetailViewModel
    let source: DeckCard
    @State private var selectedID: String?
    @State private var quantity = 1
    @State private var onlyOwned = true
    @State private var candidates: [DeckReplacementCandidate] = []

    private var visible: [DeckReplacementCandidate] {
        onlyOwned ? candidates.filter { ($0.availableOwnedCopies ?? 0) > 0 } : candidates
    }
    private var selected: DeckReplacementCandidate? { visible.first { $0.id == selectedID } }
    private var maximum: Int {
        guard let selected else { return 1 }
        return max(1, onlyOwned ? min(selected.maximumQuantity, selected.availableOwnedCopies ?? 0) : selected.maximumQuantity)
    }

    var body: some View {
        List {
            Section {
                if let card = viewModel.cardsByVariantID[source.variantID] {
                    HStack(spacing: PTLSpacing.md) {
                        CardThumbnailImageView(card: card).frame(width: 68, height: 94)
                        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                            Text(card.name).font(PTLTypography.headline)
                            Text("\(card.setAbbreviation) · \(card.collectorNumber.full)").font(.caption).foregroundStyle(theme.palette.textSecondary)
                            Text(L10n.Decks.Builder.printingInDeck(source.quantity)).font(.caption)
                        }
                    }
                    .listRowBackground(theme.palette.surface)
                }
                Stepper(value: $quantity, in: 1...maximum) {
                    LabeledContent(L10n.Decks.Builder.replacementQuantity, value: quantity.formatted())
                }.disabled(selected == nil)
                    .accessibilityIdentifier("decks.builder.replace.quantity")
                    .listRowBackground(theme.palette.surface)
                Toggle(L10n.Decks.Builder.onlyOwned, isOn: $onlyOwned)
                    .disabled(viewModel.ownershipByVariantID == nil)
                    .accessibilityIdentifier("decks.builder.replacement.ownedOnly")
                    .listRowBackground(theme.palette.surface)
            }
            Section(L10n.Decks.Builder.replacementChoices) {
                if visible.isEmpty {
                    Text(L10n.Decks.Builder.noReplacement).foregroundStyle(theme.palette.textSecondary)
                        .listRowBackground(theme.palette.surface)
                }
                ForEach(visible) { candidate in
                    Button { selectedID = candidate.id; quantity = min(quantity, maximum) } label: {
                        HStack(spacing: PTLSpacing.md) {
                            CardThumbnailImageView(card: candidate.card).frame(width: 62, height: 86)
                            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                                Text(candidate.card.name).font(PTLTypography.subheadlineSemibold)
                                Text("\(candidate.card.setAbbreviation) · \(candidate.card.collectorNumber.full)")
                                    .font(.caption.monospacedDigit()).foregroundStyle(theme.palette.textSecondary)
                                if let finish = CardPrintingPresentation.finishLabel(for: candidate.card) {
                                    Text(finish).font(.caption2).foregroundStyle(theme.palette.textSecondary)
                                }
                                if let owned = candidate.ownedCopies, let free = candidate.availableOwnedCopies {
                                    Text(L10n.Decks.Builder.ownedPrinting(owned)).font(.caption)
                                    Text(L10n.Decks.Builder.freeCopies(free)).font(.caption.weight(.medium))
                                        .foregroundStyle(free > 0 ? theme.palette.successText : theme.palette.textSecondary)
                                }
                                if candidate.copiesInDeck > 0 {
                                    Text(L10n.Decks.Builder.printingInDeck(candidate.copiesInDeck)).font(.caption2)
                                }
                            }
                            Spacer(minLength: PTLSpacing.xs)
                            Image(systemName: selectedID == candidate.id ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selectedID == candidate.id ? theme.palette.accentText : theme.palette.textSecondary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityAddTraits(selectedID == candidate.id ? .isSelected : [])
                        .accessibilityIdentifier("decks.builder.replacement.\(candidate.id)")
                        .listRowBackground(theme.palette.surface)
                }
            }
            if let message = viewModel.editMessage {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(theme.palette.warning)
                        .listRowBackground(theme.palette.surface)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(theme.palette.background)
        .foregroundStyle(theme.palette.textPrimary)
        .navigationTitle(L10n.Decks.Builder.replacePrinting)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: PTLSpacing.xs) {
                Text("\(viewModel.deck.totalCardsCount) / 60").font(.caption.monospacedDigit())
                    .foregroundStyle(theme.palette.textSecondary)
                Button {
                    guard let selected else { return }
                    if viewModel.replacePrinting(source: source, targetID: selected.id, quantity: quantity) { dismiss() }
                } label: {
                    Label("\(L10n.Decks.Builder.replacePrinting) · \(quantity)", systemImage: "arrow.left.arrow.right")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.glassProminent)
                    .disabled(selected == nil || quantity > maximum)
                    .accessibilityIdentifier("decks.builder.replacement.confirm")
            }.padding(.horizontal, PTLSpacing.screen).padding(.bottom, PTLSpacing.xs).background(.bar)
        }
        .onAppear {
            candidates = viewModel.replacementCandidates(for: source)
            onlyOwned = candidates.contains { ($0.availableOwnedCopies ?? 0) > 0 }
            selectedID = visible.first?.id
            quantity = maximum
        }
        .onChange(of: onlyOwned) { _, _ in
            if selected == nil { selectedID = visible.first?.id }
            quantity = min(quantity, maximum)
        }
    }
}
