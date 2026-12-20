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
            content
                .navigationTitle(L10n.Decks.Builder.addCard)
                .navigationBarTitleDisplayMode(.inline)
                .searchable(
                    text: Bindable(viewModel).searchText,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: L10n.Decks.Builder.searchPrompt
                )
                .task { await viewModel.loadSearchCatalog() }
                .task(id: viewModel.searchText) { await viewModel.updateSearchResults() }
                .toolbar {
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
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func resultRow(_ card: PokemonCard) -> some View {
        HStack(spacing: PTLSpacing.md) {
            SearchResultRowView(card: card)

            copiesBadge(for: card)

            Button {
                Task { await viewModel.addCard(card) }
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(
                        viewModel.canAddCopy(of: card)
                            ? appTheme.palette.accent
                            : appTheme.palette.textSecondary
                    )
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.canAddCopy(of: card) || viewModel.isSavingEdit)
            .accessibilityLabel(L10n.Decks.Builder.addCard)
        }
    }

    @ViewBuilder
    private func copiesBadge(for card: PokemonCard) -> some View {
        let copies = viewModel.copiesInDeck(of: card)
        if copies > 0 {
            VStack(alignment: .trailing, spacing: PTLSpacing.xxs) {
                Text(verbatim: "\(copies)x")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(appTheme.palette.textPrimary)
                Text(L10n.Decks.Builder.inDeck)
                    .font(.caption2)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }
}
