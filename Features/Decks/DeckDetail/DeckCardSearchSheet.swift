import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Add-card sheet for the manual deck builder (slice 3.3): searches the
/// catalog through `DeckDetailViewModel` (same index/filter pipeline as
/// the Search feature) and adds one copy per tap. Rows at their copy
/// limit show a disabled button instead of failing after the tap.
struct DeckCardSearchSheet: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss

    let viewModel: DeckDetailViewModel

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchFilters
                HStack {
                    Label(viewModel.format.displayName, systemImage: "checkmark.shield")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .accessibilityLabel(L10n.Decks.Detail.format)
                        .accessibilityValue(viewModel.format.displayName)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PTLSpacing.screen)
                .padding(.bottom, PTLSpacing.xs)
                if let message = viewModel.editMessage {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.warning)
                        .padding(.horizontal, PTLSpacing.screen)
                        .padding(.vertical, PTLSpacing.xs)
                }
                content
            }
                .background(appTheme.palette.background)
                .navigationTitle(L10n.Decks.Builder.addCard)
                .navigationBarTitleDisplayMode(.inline)
                .searchable(
                    text: Bindable(viewModel).searchText,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: L10n.Decks.Builder.searchPrompt
                )
                .task { await viewModel.loadSearchCatalog() }
                .task(id: viewModel.builderSearchRequest) { await viewModel.updateSearchResults() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Text(verbatim: "\(viewModel.deck.totalCardsCount) / 60")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(appTheme.palette.accentText)
                            .accessibilityLabel(L10n.Decks.Detail.totalCards)
                            .accessibilityValue("\(viewModel.deck.totalCardsCount) / 60")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.Decks.Builder.done) {
                            dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoadingSearchCatalog || viewModel.isLoading {
            PTLStateView(PTLStateContent(kind: .loading, title: L10n.Common.loading))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = viewModel.searchErrorMessage {
            PTLStateView(PTLStateContent(kind: .error, title: L10n.Common.errorTitle, message: error))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !viewModel.isSearchActive {
            PTLStateView(
                PTLStateContent(
                    kind: .empty,
                    title: L10n.Decks.Builder.addCard,
                    message: L10n.Decks.Builder.searchIdle,
                    systemImage: "magnifyingglass"
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.searchResults.isEmpty {
            PTLStateView(
                PTLStateContent(
                    kind: .noResults,
                    title: L10n.Common.noResultsTitle,
                    message: L10n.Common.noResultsMessage(query: viewModel.searchText)
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(viewModel.searchResults) { card in
                resultRow(card)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var searchFilters: some View {
        HStack(spacing: PTLSpacing.sm) {
            Menu {
                Picker(L10n.Common.filters, selection: Bindable(viewModel).searchCardType) {
                    Text(L10n.Common.all).tag(CardType?.none)
                    ForEach([CardType.pokemon, .trainer, .energy, .unknown], id: \.self) { type in
                        Text(type.myCollectionLabel).tag(Optional(type))
                    }
                }
            } label: {
                Label(viewModel.searchCardType?.myCollectionLabel ?? L10n.Common.filters, systemImage: "slider.horizontal.3")
                    .font(.subheadline.weight(.medium))
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("decks.builder.search.filters")
            Spacer(minLength: PTLSpacing.xs)
            if viewModel.ownershipByVariantID != nil {
                Toggle(L10n.Decks.Builder.onlyOwned, isOn: Bindable(viewModel).searchOwnedOnly)
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("decks.builder.search.ownedOnly")
            }
        }
        .padding(.horizontal, PTLSpacing.screen)
    }

    private func resultRow(_ card: PokemonCard) -> some View {
        HStack(alignment: .center, spacing: PTLSpacing.md) {
            CardThumbnailImageView(card: card)
                .frame(width: 56, height: 77)
                .accessibilityHidden(true)
            resultMetadata(card)
                .frame(maxWidth: .infinity, alignment: .leading)
            addButton(card)
        }
        .padding(.vertical, PTLSpacing.xs)
        .listRowBackground(appTheme.palette.background)
        .accessibilityIdentifier("decks.builder.search.result.\(card.id)")
    }

    private func resultMetadata(_ card: PokemonCard) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
            Text(card.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)

            Text(verbatim: "\(card.setAbbreviation) · \(card.collectorNumber.full)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(appTheme.palette.textSecondary)

            if let rarity = card.rarity?.designation {
                Text(rarity)
                    .font(.caption2)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            Text(L10n.Decks.Builder.printingInDeck(viewModel.copiesOfPrinting(card.id)))
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            if let copies = viewModel.ownedCopies(for: card.id, catalogLanguage: card.language) {
                Text(L10n.Decks.Builder.ownedPrinting(copies))
                    .font(.caption)
                    .foregroundStyle(copies > 0 ? appTheme.palette.successText : appTheme.palette.textSecondary)
            }
            if !viewModel.canAddCopy(of: card) {
                Text(L10n.Decks.Builder.copyLimitReached)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.warning)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func addButton(_ card: PokemonCard) -> some View {
        let enabled = viewModel.canAddCopy(of: card) && !viewModel.isSavingEdit
        return Button {
            Task { await viewModel.addCard(card) }
        } label: {
            Image(systemName: "plus")
                .font(.headline)
                .frame(width: 44, height: 44)
                .foregroundStyle(enabled ? appTheme.palette.accentText : appTheme.palette.textSecondary)
                .background(appTheme.palette.surfaceMuted, in: RoundedRectangle(cornerRadius: PTLCornerRadius.md))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(L10n.Decks.Builder.addCard)
        .accessibilityHint(card.name)
        .accessibilityIdentifier("decks.builder.search.add.\(card.id)")
    }
}
