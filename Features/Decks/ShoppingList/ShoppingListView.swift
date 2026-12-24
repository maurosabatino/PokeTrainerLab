import PokeTrainerLabDomain
import SwiftUI
import UIKit
import PokeTrainerLabDesignSystem

struct ShoppingListView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.leagueDayWorkspace) private var leagueDayWorkspace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @PTLStoredLayout("shoppingList") private var layout
    @State private var viewModel: ShoppingListViewModel
    @State private var showCopiedFeedback = false
    @State private var budgetText = ""

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository,
        pricingProvider: (any CardPricingProvider)? = nil,
        cardTraderWorkspace: CardTraderWorkspace? = nil,
        logger: AppLogger? = nil
    ) {
        _viewModel = State(
            initialValue: ShoppingListViewModel(
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
                pricingProvider: pricingProvider,
                cardTraderWorkspace: cardTraderWorkspace,
                logger: logger
            )
        )
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PTLSpacing.md) {
                content
            }
            .padding(
                .horizontal,
                layout == .grid ? PTLCardGridLayout.screenInset : PTLSpacing.md
            )
            .padding(.bottom, PTLSpacing.xl)
        }
        .background(appTheme.palette.background)
        .navigationTitle(L10n.Decks.Shopping.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .task {
            let loans = (try? await leagueDayWorkspace?.repository.outstandingLoans()) ?? []
            await viewModel.load(loans: loans)
        }
        .overlay(alignment: .bottom) { copiedFeedback }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: showCopiedFeedback)
        .sensoryFeedback(.success, trigger: showCopiedFeedback)
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            PTLStateView(PTLStateContent(kind: .loading, title: L10n.Common.loading))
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
            let plan = viewModel.purchasePlan
            summaryHeader
            purchasePlanHeader(plan: plan)
            if viewModel.hasCardTrader {
                CardTraderDeckCostView(
                    outcome: viewModel.cardTraderCostOutcome,
                    isLoading: viewModel.isCalculatingCardTraderCost,
                    errorMessage: viewModel.cardTraderCostErrorMessage,
                    onCalculate: { await viewModel.calculateCardTraderCost() }
                )
                .padding(PTLSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    appTheme.palette.surface,
                    in: RoundedRectangle(cornerRadius: appTheme.cornerRadius)
                )
            }
            // One lazy grid for both presentations, the
            // Collection/Decks pattern: toggling only changes the
            // columns and the cell content, so scroll position and
            // cell identity survive instead of the branch swap
            // destroying both (performance audit 2026-12-19).
            LazyVGrid(
                columns: layout == .grid
                    ? PTLCollectionLayout.gridColumns
                    : [GridItem(.flexible())],
                spacing: layout == .grid ? PTLCardGridLayout.rowSpacing : PTLSpacing.md
            ) {
                ForEach(plan.lines) { line in
                    if layout == .grid {
                        ShoppingListGridCell(
                            line: line,
                            card: viewModel.representativeCard(for: line.item)
                        )
                    } else {
                        itemRow(line)
                    }
                }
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
        .foregroundStyle(appTheme.palette.textSecondary)
        .padding(.top, PTLSpacing.xs)
    }

    private func itemRow(_ line: PurchasePlanLine) -> some View {
        let item = line.item
        return HStack(spacing: PTLSpacing.md) {
            cardArtwork(for: item)
            VStack(alignment: .leading, spacing: PTLSpacing.xxs) {
                Text(item.name)
                    .font(.headline)
                    .foregroundStyle(appTheme.palette.textPrimary)
                if let card = viewModel.representativeCard(for: item) {
                    Text(verbatim: "\(card.setAbbreviation) · \(card.collectorNumber.full)")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                Text(L10n.Decks.Shopping.ownedRequired(owned: item.owned, required: item.required))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                Text(L10n.Decks.Shopping.neededBy(deckNames: item.deckNames.joined(separator: ", ")))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                priceLine(line)
                marketplaceLinks(for: item)
            }
            Spacer(minLength: 0)
            PTLBadge(
                "−\(item.missing)",
                foreground: appTheme.palette.warning,
                background: appTheme.palette.tint
            )
        }
        .padding(PTLSpacing.md)
        .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: appTheme.cornerRadius))
    }

    private func purchasePlanHeader(plan: PurchasePlan) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            Text(L10n.Decks.Shopping.planTitle)
                .font(.headline)
                .foregroundStyle(appTheme.palette.textPrimary)
            HStack(spacing: PTLSpacing.sm) {
                Text(L10n.Decks.Shopping.budgetLabel)
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
                TextField(L10n.Decks.Shopping.budgetPlaceholder, text: $budgetText)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 140)
                    .accessibilityIdentifier("shopping.budget")
                    .onChange(of: budgetText) { _, newValue in
                        applyBudgetText(newValue)
                    }
                Text(verbatim: "EUR")
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            Text(L10n.Decks.Shopping.planTotal(euroText(plan.estimatedTotalEUR)))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
            if let remaining = plan.remainingBudgetEUR {
                Text(
                    remaining >= 0
                        ? L10n.Decks.Shopping.planRemaining(euroText(remaining))
                        : L10n.Decks.Shopping.planOver(euroText(-remaining))
                )
                .font(.caption)
                .foregroundStyle(remaining >= 0 ? appTheme.palette.textSecondary : appTheme.palette.warning)
            }
            if plan.unpricedLineCount > 0 {
                Text(L10n.Decks.Shopping.planUnpriced(plan.unpricedLineCount))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            Text(L10n.Decks.Shopping.priceDisclaimer)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
        .padding(PTLSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(appTheme.palette.surface, in: RoundedRectangle(cornerRadius: appTheme.cornerRadius))
        .onAppear {
            if budgetText.isEmpty, let budget = viewModel.budgetEUR {
                budgetText = String(budget)
            }
        }
    }

    private func applyBudgetText(_ text: String) {
        let normalized = text
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        if normalized.isEmpty {
            viewModel.setBudgetEUR(nil)
        } else if let value = Double(normalized) {
            viewModel.setBudgetEUR(value)
        }
    }

    @ViewBuilder
    private func priceLine(_ line: PurchasePlanLine) -> some View {
        if let unitPrice = line.unitPriceEUR, let estimate = line.estimatedCostEUR {
            Text(L10n.Decks.Shopping.lineEstimate(euroText(unitPrice), euroText(estimate)))
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            if let fitsBudget = line.fitsBudget {
                Text(
                    fitsBudget
                        ? L10n.Decks.Shopping.fitsBudget
                        : L10n.Decks.Shopping.overBudget
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(fitsBudget ? appTheme.palette.accentText : appTheme.palette.warning)
            }
        } else {
            Text(L10n.Decks.Shopping.noPrice)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    private func marketplaceLinks(for item: ShoppingListItem) -> some View {
        HStack(spacing: PTLSpacing.md) {
            ForEach(MarketplaceSearch.allCases, id: \.self) { marketplace in
                if let url = marketplace.searchURL(cardName: item.name) {
                    Link(destination: url) {
                        Label(
                            L10n.Decks.Shopping.searchOn(marketplace.displayName),
                            systemImage: "arrow.up.right.square"
                        )
                        .font(.caption.weight(.semibold))
                    }
                    .accessibilityIdentifier("shopping.marketplaceLink")
                }
            }
        }
    }

    private func euroText(_ value: Double) -> String {
        value.formatted(.currency(code: "EUR"))
    }

    @ViewBuilder
    private func cardArtwork(for item: ShoppingListItem) -> some View {
        let url = viewModel.representativeCard(for: item)?.images.front
        CachedAsyncImage(url: url, bucket: .rowThumbnail) { phase in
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
        PTLStateView(
            PTLStateContent(kind: .empty, title: title, message: description, systemImage: systemImage)
        )
    }

    private func errorState(message: String) -> some View {
        PTLStateView(
            PTLStateContent(
                kind: .error,
                title: L10n.Common.errorTitle,
                message: message,
                systemImage: "exclamationmark.triangle.fill",
                actionTitle: L10n.Decks.Shopping.retry
            )
        ) {
            Task { await viewModel.load() }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            AppOverflowMenu {
                PTLLayoutPicker(
                    layout: $layout,
                    viewLabel: L10n.Common.view,
                    listLabel: L10n.Common.layoutList,
                    gridLabel: L10n.Common.layoutGrid
                )
                Divider()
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
