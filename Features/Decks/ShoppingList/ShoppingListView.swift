import PokeTrainerLabDomain
import SwiftUI
import UIKit

struct ShoppingListView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewModel: ShoppingListViewModel
    @State private var showCopiedFeedback = false

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(
            initialValue: ShoppingListViewModel(
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
                logger: logger
            )
        )
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PTLSpacing.md) {
                content
            }
            .padding(.horizontal)
            .padding(.bottom, PTLSpacing.xl)
        }
        .background(appTheme.palette.background)
        .navigationTitle(L10n.Decks.Shopping.title)
        .toolbar { toolbarContent }
        .task { await viewModel.load() }
        .overlay(alignment: .bottom) { copiedFeedback }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: showCopiedFeedback)
        .sensoryFeedback(.success, trigger: showCopiedFeedback)
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
        } else if let errorMessage = viewModel.errorMessage {
            errorState(message: errorMessage)
                .padding(.top, PTLSpacing.xxl)
        } else if viewModel.deckCount == 0 {
            emptyState(
                title: L10n.Decks.Shopping.noDecksTitle,
                description: L10n.Decks.Shopping.noDecksDescription,
                systemImage: "rectangle.stack.badge.plus"
            )
            .padding(.top, PTLSpacing.xxl)
        } else if viewModel.shoppingList.isEmpty {
            emptyState(
                title: L10n.Decks.Shopping.emptyTitle,
                description: L10n.Decks.Shopping.emptyDescription,
                systemImage: "checkmark.seal.fill"
            )
            .padding(.top, PTLSpacing.xxl)
        } else {
            summaryHeader
            ForEach(viewModel.shoppingList.items) { item in
                itemRow(item)
            }
        }
    }

    private var summaryHeader: some View {
        Text(
            L10n.Decks.Shopping.summary(
                copies: viewModel.shoppingList.totalMissingCopies,
                distinct: viewModel.shoppingList.distinctCount
            )
        )
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(PTLColors.secondaryText)
        .padding(.top, PTLSpacing.xs)
    }

    private func itemRow(_ item: ShoppingListItem) -> some View {
        HStack(spacing: PTLSpacing.md) {
            cardArtwork(for: item)
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Text(item.name)
                    .font(.headline)
                    .foregroundStyle(PTLColors.primaryText)
                if let card = viewModel.representativeCard(for: item) {
                    Text(verbatim: "\(card.setAbbreviation) · \(card.collectorNumber.full)")
                        .font(.caption)
                        .foregroundStyle(PTLColors.secondaryText)
                }
                Text(L10n.Decks.Shopping.ownedRequired(owned: item.owned, required: item.required))
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
                Text(L10n.Decks.Shopping.neededBy(deckNames: item.deckNames.joined(separator: ", ")))
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
            }
            Spacer(minLength: 0)
            PTLBadge(
                "−\(item.missing)",
                foreground: PTLColors.warning,
                background: appTheme.palette.tint
            )
        }
        .padding(PTLSpacing.md)
        .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: appTheme.cornerRadius))
    }

    @ViewBuilder
    private func cardArtwork(for item: ShoppingListItem) -> some View {
        let url = viewModel.representativeCard(for: item)?.images.front
        CachedAsyncImage(url: url) { phase in
            switch phase {
            case let .success(image):
                image
                    .resizable()
                    .scaledToFit()
            default:
                Image(systemName: "rectangle.portrait.on.rectangle.portrait")
                    .font(.title3)
                    .foregroundStyle(appTheme.palette.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(appTheme.palette.tint)
            }
        }
        .frame(width: 46, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func emptyState(title: String, description: String, systemImage: String) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(description)
        }
    }

    private func errorState(message: String) -> some View {
        ContentUnavailableView {
            Label(L10n.Common.errorTitle, systemImage: "exclamationmark.triangle.fill")
        } description: {
            Text(message)
        } actions: {
            Button(L10n.Decks.Shopping.retry) {
                Task { await viewModel.load() }
            }
            .buttonStyle(.borderedProminent)
            .tint(PTLColors.accent(for: appTheme))
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                copyList()
            } label: {
                Label(L10n.Decks.Shopping.copyList, systemImage: "doc.on.doc")
            }
            .disabled(viewModel.shoppingList.isEmpty)
            ShareLink(item: viewModel.exportText()) {
                Label(L10n.Decks.Shopping.shareList, systemImage: "square.and.arrow.up")
            }
            .disabled(viewModel.shoppingList.isEmpty)
        }
    }

    @ViewBuilder
    private var copiedFeedback: some View {
        if showCopiedFeedback {
            Text(L10n.Decks.Detail.copied)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.heroText)
                .padding(.horizontal, PTLSpacing.md)
                .padding(.vertical, PTLSpacing.sm)
                .background(appTheme.palette.hero)
                .clipShape(Capsule())
                .padding(.bottom, PTLSpacing.xl)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale))
        }
    }

    private func copyList() {
        UIPasteboard.general.string = viewModel.exportText()
        showCopiedFeedback = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            showCopiedFeedback = false
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        ShoppingListView(
            cardRepository: PreviewShoppingCardRepository(),
            cardOwnershipRepository: PreviewShoppingOwnershipRepository(),
            deckRepository: PreviewShoppingDeckRepository()
        )
    }
}

private struct PreviewShoppingCardRepository: CardRepository {
    func cards() async throws -> [PokemonCard] { [TestPreviewFactory.card()] }
    func cards(set _: CardSet) async throws -> [PokemonCard] { [TestPreviewFactory.card()] }
    func card(id _: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard { TestPreviewFactory.card() }

    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        [TestPreviewFactory.card()]
    }

    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        [TestPreviewFactory.card()]
    }

    func cards(
        setAbbreviation _: String,
        collectorNumber _: String,
        language _: CardLanguage
    ) async throws -> [PokemonCard] {
        [TestPreviewFactory.card()]
    }
}

private struct PreviewShoppingOwnershipRepository: CardOwnershipRepository {
    func ownerships() async throws -> [CardOwnership] {
        [CardOwnership(variantID: TestPreviewFactory.card().id, copiesCount: 1)]
    }

    func ownership(for _: String) async throws -> CardOwnership? { nil }
    func save(_: CardOwnership) async throws {}
    func deleteOwnership(for _: String) async throws {}
}

private struct PreviewShoppingDeckRepository: DeckRepository {
    func decks() async throws -> [Deck] {
        let card = TestPreviewFactory.card()
        return [
            Deck(
                name: "Preview Deck",
                cards: [
                    DeckCard(
                        variantID: card.id,
                        functionalCardID: card.identity.functionalCardID,
                        deckLimitID: card.identity.deckLimitID,
                        section: .pokemon,
                        quantity: 4
                    )
                ]
            )
        ]
    }

    func deck(id _: Deck.ID) async throws -> Deck? { nil }
    func save(_: Deck) async throws {}
    func delete(id _: Deck.ID) async throws {}
}
#endif
