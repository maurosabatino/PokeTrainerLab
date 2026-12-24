import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class CardDetailViewModel {
    private(set) var pricing: CardPricing?
    private(set) var isLoadingPricing = false
    private(set) var pricingErrorMessage: String?
    /// CardTrader Zero lookup for this card (BYOK, opt-in). Nil until
    /// the first lookup runs; `.disabled`/`.noToken` render as hints
    /// and never touch the network.
    private(set) var cardTraderOutcome: CardTraderQuoteOutcome?
    private(set) var isLoadingCardTrader = false
    private(set) var cardTraderErrorMessage: String?
    /// Real recorded price snapshots for this card (base printing
    /// plus this variant), oldest first. Feeds the market hero
    /// sparkline; fresh captures merge in memory instead of
    /// re-reading the whole archive.
    private(set) var priceHistory: [PriceSnapshot] = []
    private(set) var card: PokemonCard?
    private(set) var variants: [PokemonCard] = []
    private(set) var lensPrintings: [PokemonCard] = []
    private(set) var printingGroups: [CardPrintingGroup] = []
    private var selectedVariantByPrinting: [CardPrintingIdentity: String] = [:]
    var selectedPrintingGroup: CardPrintingGroup? {
        guard let card else { return nil }
        return printingGroups.first { $0.id == CardPrintingIdentity(card: card) }
    }
    private var pricingRequest: UUID?
    private var cardTraderRequest: UUID?
    /// Language the ownership steppers edit. One selector for the
    /// whole printings section, defaulting to the catalog language
    /// (Italian for the international catalog); other tracked
    /// languages stay visible as flag chips on each variant row.
    private(set) var selectedOwnershipLanguage: CardLanguage
    private(set) var ownershipsByVariantID: [String: CardOwnership] = [:]
    private(set) var deckUsages: [CardDeckUsage] = []
    private(set) var isLoading = false
    private(set) var isUpdatingOwnership = false
    private(set) var errorMessage: String?

    private let cardID: PokemonCard.ID
    private let cardLanguage: CardLanguage
    private let knownVariants: [PokemonCard]
    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let findDecksUsingCardUseCase: FindDecksUsingCardUseCase
    private let buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase
    private let updateCardOwnershipUseCase: UpdateCardOwnershipUseCase
    private let logger: AppLogger?
    private var deepRepository: (any DeepCollectionRepository)?
    private let deepUseCase = DeepCollectionUseCase()

    func configure(deepRepository: (any DeepCollectionRepository)?) {
        if self.deepRepository == nil {
            self.deepRepository = deepRepository
        }
    }

    init(
        cardID: PokemonCard.ID,
        cardLanguage: CardLanguage,
        variants: [PokemonCard] = [],
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        findDecksUsingCardUseCase: FindDecksUsingCardUseCase = FindDecksUsingCardUseCase(),
        buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase = BuildExpansionOwnershipSummaryUseCase(),
        updateCardOwnershipUseCase: UpdateCardOwnershipUseCase = UpdateCardOwnershipUseCase(),
        logger: AppLogger? = nil
    ) {
        self.cardID = cardID
        self.cardLanguage = cardLanguage
        selectedOwnershipLanguage = cardLanguage
        knownVariants = variants
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.findDecksUsingCardUseCase = findDecksUsingCardUseCase
        self.buildExpansionOwnershipSummaryUseCase = buildExpansionOwnershipSummaryUseCase
        self.updateCardOwnershipUseCase = updateCardOwnershipUseCase
        self.logger = logger
    }

    func load(loadSupplementary: Bool = true) async {
        isLoading = true
        errorMessage = nil

        let interval = PerformanceSignpost.begin("CardDetail.Load")
        defer {
            PerformanceSignpost.end("CardDetail.Load", interval)
            isLoading = false
        }
        do {
            let loadedCard = try await cardRepository.cardForBrowsing(id: cardID, language: cardLanguage)
            // The navigation payload is a snapshot. Anniversary aliases
            // must use the same current classification as catalog browsing.
            let useCatalogSiblings = knownVariants.isEmpty || loadedCard.setCode == "30th"
            let siblings = useCatalogSiblings
                ? await siblingVariants(of: loadedCard)
                : knownVariants.filter { FindCatalogPrintingsUseCase.isSamePhysicalPrinting($0, loadedCard) }
            let related = await relatedPrintings(of: loadedCard)
            let printings = canonicalPrintings([loadedCard] + siblings + related, preferredSet: loadedCard.setCode)
            try Task.checkCancellation()
            if let cardOwnershipRepository {
                ownershipsByVariantID = try await loadOwnerships(
                    for: printings, loadedCard: loadedCard,
                    repository: cardOwnershipRepository
                )
            }
            try Task.checkCancellation()
            lensPrintings = printings
            printingGroups = CardPrintingGroup.grouped(printings)
            selectedVariantByPrinting.removeAll()
            let initial = printings.first { $0.identity.variantID == loadedCard.identity.variantID }
                ?? printings.first { Self.legacyAliasIDs(for: $0).contains(loadedCard.identity.variantID) }
                ?? loadedCard
            let printingID = CardPrintingIdentity(card: initial)
            variants = printingGroups.first { $0.id == printingID }?.variants ?? [initial]
            selectedVariantByPrinting[printingID] = initial.identity.variantID
            card = initial
            if loadSupplementary {
                await loadSelectedSupplementary()
            }
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Failed loading card detail \(cardID): \(error)")
            card = nil
            variants = []
            lensPrintings = []
            printingGroups = []
            selectedVariantByPrinting.removeAll()
            ownershipsByVariantID = [:]
            deckUsages = []
            priceHistory = []
            errorMessage = L10n.CardDetail.loadError
        }
    }

    /// Returning from an artist/species push must keep the card and the
    /// selected finishing/stamp. Refresh only ownership rather than rerunning
    /// the initial card selection and rebuilding its printing groups.
    func refreshVisibleOwnership() async {
        guard let card, let cardOwnershipRepository else { return }
        do {
            let refreshed = try await loadOwnerships(
                for: lensPrintings, loadedCard: card, repository: cardOwnershipRepository
            )
            try Task.checkCancellation()
            guard self.card?.identity.variantID == card.identity.variantID else { return }
            ownershipsByVariantID = refreshed
        } catch is CancellationError {
            return
        } catch {
            logger?.warning("Failed refreshing card ownership after navigation: \(error)")
        }
    }

    /// Deck usage is shown only when a deck repository was injected.
    var showsDeckUsage: Bool { deckRepository != nil }

    func refreshDeckUsages() async {
        guard let card else { return }
        await loadDeckUsages(for: card)
    }

    private func loadDeckUsages(for card: PokemonCard) async {
        guard let deckRepository else {
            deckUsages = []
            return
        }
        do {
            let decks = try await deckRepository.decks()
            guard !Task.isCancelled, self.card?.identity.variantID == card.identity.variantID else { return }
            deckUsages = findDecksUsingCardUseCase.execute(card: card, decks: decks)
        } catch {
            // Deck usage is supplementary: log and keep the detail usable.
            guard !Task.isCancelled, self.card?.identity.variantID == card.identity.variantID else { return }
            logger?.error("Failed loading decks for card \(card.id): \(error)")
            deckUsages = []
        }
    }

    func loadPricing(
        using provider: (any CardPricingProvider)?,
        selection: MarketplaceCatalogSelection = MarketplaceCatalogSelection()
    ) async {
        guard let card, let provider, card.sourceMetadata.provider == .tcgDex, !isLoadingPricing else { return }
        // The identity suffix also includes foil variants; the API ID uses set and collector number.
        let remoteID = "\(card.setCode)-\(card.collectorNumber.numerator)"
        let request = UUID()
        pricingRequest = request
        isLoadingPricing = true
        pricingErrorMessage = nil
        defer {
            if pricingRequest == request { isLoadingPricing = false }
        }
        do {
            let cached = try await provider.cachedPricing(cardID: remoteID, language: card.language)
            guard pricingRequest == request, !Task.isCancelled else { return }
            pricing = cached
        } catch {
            logger?.error("Failed loading cached prices: \(error)")
        }
        do {
            let refreshed = try await provider.refreshPricing(cardID: remoteID, language: card.language)
            guard pricingRequest == request, !Task.isCancelled else { return }
            pricing = refreshed
            await capturePriceSnapshots(from: refreshed, selection: selection)
        } catch is CancellationError {
            return
        } catch {
            guard pricingRequest == request, !Task.isCancelled else { return }
            logger?.error("Failed refreshing prices: \(error)")
            pricingErrorMessage = L10n.CardDetail.pricingError
        }
    }

    func loadCardTraderQuote(
        workspace: CardTraderWorkspace?, forceRefresh: Bool = false,
        marketplacePreferences: MarketplacePreferences? = nil
    ) async {
        guard let card, let workspace, !isLoadingCardTrader else { return }
        let request = UUID()
        cardTraderRequest = request
        isLoadingCardTrader = true
        cardTraderErrorMessage = nil
        defer {
            if cardTraderRequest == request { isLoadingCardTrader = false }
        }
        do {
            let outcome = try await CardTraderQuoteService(
                workspace: workspace
            ).outcome(
                for: CardTraderCardReference(card: card),
                forceRefresh: forceRefresh,
                marketplacePreferences: marketplacePreferences
            )
            guard cardTraderRequest == request, !Task.isCancelled else { return }
            cardTraderOutcome = outcome
            if case let .quote(quote) = outcome,
               let snapshot = deepUseCase.snapshot(
                   from: quote, variantID: card.identity.variantID
               ) {
                await appendSnapshots([snapshot])
            }
        } catch let error as CardTraderError {
            guard cardTraderRequest == request, !Task.isCancelled else { return }
            cardTraderErrorMessage = L10n.CardTrader.errorText(error)
        } catch {
            guard cardTraderRequest == request, !Task.isCancelled else { return }
            logger?.error("CardTrader quote failed: \(type(of: error))")
            cardTraderErrorMessage = L10n.CardTrader.errorNetwork
        }
    }

    func confirmCardTraderMapping(
        candidate: CardTraderMappingCandidate,
        reference: CardTraderCardReference,
        workspace: CardTraderWorkspace?,
        marketplacePreferences: MarketplacePreferences? = nil
    ) async {
        guard let workspace else { return }
        CardTraderQuoteService(workspace: workspace).confirmMapping(
            candidate: candidate, reference: reference
        )
        cardTraderOutcome = nil
        await loadCardTraderQuote(
            workspace: workspace,
            marketplacePreferences: marketplacePreferences
        )
    }

    func incrementOwnership(for variant: PokemonCard) async {
        await incrementOwnership(for: variant, language: cardLanguage)
    }

    func decrementOwnership(for variant: PokemonCard) async {
        await decrementOwnership(for: variant, language: cardLanguage)
    }

    func incrementOwnership(for variant: PokemonCard, language: CardLanguage) async {
        await updateOwnership(for: variant, operation: .increment, language: language)
    }

    func decrementOwnership(for variant: PokemonCard, language: CardLanguage) async {
        await updateOwnership(for: variant, operation: .decrement, language: language)
    }

    func copiesCount(for variant: PokemonCard, language: CardLanguage) -> Int {
        ownershipsByVariantID[variant.identity.variantID]?
            .copies(in: language, catalogLanguage: cardLanguage) ?? 0
    }

    func selectOwnershipLanguage(_ language: CardLanguage) {
        selectedOwnershipLanguage = language
    }

    /// Languages offered by the flag selector: catalog first, then
    /// every supported copy language, then any other language already
    /// tracked on these printings (never hide recorded copies behind
    /// an unselectable language).
    var supportedOwnershipLanguages: [CardLanguage] {
        var seen: [CardLanguage] = []
        let tracked = variants.flatMap { trackedLanguages(for: $0) }
        for language in [cardLanguage] + CardLanguage.ownedCopyLanguages + tracked
        where !seen.contains(language) {
            seen.append(language)
        }
        return seen
    }

    /// Languages with recorded copies on this printing, in selector
    /// order. Legacy unspecified copies count as the catalog language.
    /// Shown as flag chips so switching the stepper language never
    /// hides copies tracked in another language.
    func trackedLanguages(for variant: PokemonCard) -> [CardLanguage] {
        guard let ownership = ownershipsByVariantID[variant.identity.variantID],
              ownership.copiesCount > 0 else { return [] }
        if ownership.copiesByLanguage.isEmpty {
            return [cardLanguage]
        }
        let tracked = ownership.copiesByLanguage.keys.map { CardLanguage(identifier: $0) }
        let ordered = ([cardLanguage] + CardLanguage.ownedCopyLanguages)
            .filter { tracked.contains($0) }
        return ordered + tracked.filter { !ordered.contains($0) }.sorted()
    }

    /// Ownership read with legacy phantom-variant merge.
    ///
    /// Before the 30th mapper fix, a stamped holo printing exploded
    /// into plain `normal` (primary ID), `__normal+stamp-…` and
    /// `__holo` rows, and copies may be recorded on any of them. The
    /// canonical variant now carries the stamp in its foil type
    /// (`holo+stamp-…`). On read, alias rows are summed per language
    /// into the canonical ID, persisted there, and the alias rows
    /// deleted — so `__holo` ownership is never lost and every other
    /// surface sees the merged count from then on. A persistence
    /// failure still shows the merged count for this session and is
    /// logged; the alias rows then merge again on the next load.
    private func loadOwnerships(
        for printings: [PokemonCard],
        loadedCard: PokemonCard,
        repository: CardOwnershipRepository
    ) async throws -> [String: CardOwnership] {
        var aliasByCanonicalID: [String: [String]] = [:]
        var ids = Set(printings.map(\.identity.variantID))
        for variant in printings {
            let aliases = Self.legacyAliasIDs(for: variant)
                .filter { !ids.contains($0) }
            guard !aliases.isEmpty else { continue }
            aliasByCanonicalID[variant.identity.variantID] = aliases
            ids.formUnion(aliases)
        }
        // The loaded card itself may be a stale phantom row; only
        // fetch it separately when it is not an alias being merged.
        if !aliasByCanonicalID.values.flatMap({ $0 }).contains(loadedCard.identity.variantID) {
            ids.insert(loadedCard.identity.variantID)
        }
        let ownerships = try await repository.ownerships(for: ids)
        try Task.checkCancellation()
        var byVariantID = ownerships.dictionaryByVariantID()
        for (canonicalID, aliases) in aliasByCanonicalID {
            let aliasRows = aliases.compactMap { byVariantID.removeValue(forKey: $0) }
            guard !aliasRows.isEmpty else { continue }
            let merged = Self.mergedOwnership(
                canonicalID: canonicalID,
                rows: [byVariantID[canonicalID]].compactMap { $0 } + aliasRows,
                catalogLanguage: cardLanguage
            )
            if merged.copiesCount > 0 {
                byVariantID[canonicalID] = merged
            } else {
                byVariantID.removeValue(forKey: canonicalID)
            }
            do {
                if merged.copiesCount > 0 {
                    try await repository.save(merged)
                }
                try await repository.deleteOwnerships(for: aliasRows.map(\.variantID))
            } catch {
                logger?.error(
                    "Failed persisting legacy variant merge for \(canonicalID): \(error)"
                )
            }
        }
        return byVariantID
    }

    /// Phantom IDs the pre-fix mapper produced for a stamped holo:
    /// plain `__holo` and `__normal+stamp-…` beside the canonical
    /// `holo+stamp-…` foil (which may itself be the primary ID).
    static func legacyAliasIDs(for variant: PokemonCard) -> [String] {
        // The repository handles 30th with stronger evidence and a single
        // language-preserving transaction. Do not mask an event print here.
        guard variant.setCode != "30th", let foilType = variant.foil?.type,
              foilType.hasPrefix("holo+stamp-") else { return [] }
        let variantID = variant.identity.variantID
        let baseID = variantID.components(separatedBy: "__").first ?? variantID
        let stampSuffix = String(foilType.dropFirst("holo".count))
        return ["\(baseID)__holo", "\(baseID)__normal\(stampSuffix)"]
            .filter { $0 != variantID }
    }

    /// Sum per language across canonical + alias rows; legacy
    /// unspecified copies are attributed to the catalog language.
    static func mergedOwnership(
        canonicalID: String,
        rows: [CardOwnership],
        catalogLanguage: CardLanguage
    ) -> CardOwnership {
        var map: [String: Int] = [:]
        for row in rows {
            if row.copiesByLanguage.isEmpty {
                if row.copiesCount > 0 {
                    map[catalogLanguage.identifier, default: 0] += row.copiesCount
                }
            } else {
                for (language, count) in row.copiesByLanguage {
                    map[language, default: 0] += count
                }
            }
        }
        return CardOwnership(variantID: canonicalID, copiesByLanguage: map)
    }

    func copiesCount(for variant: PokemonCard) -> Int {
        ownershipsByVariantID[variant.identity.variantID]?.copiesCount ?? 0
    }

    func ownership(for variant: PokemonCard) -> CardOwnership? {
        ownershipsByVariantID[variant.identity.variantID]
    }

    func variantTitle(for variant: PokemonCard) -> String {
        let identity = CardPrintingIdentity(card: variant)
        let group = printingGroups.first { $0.id == identity }
        return CardPrintingPresentation.railTitle(for: variant, among: group?.variants ?? [variant])
    }

    /// Sibling printings from the catalog when the caller did not pass
    /// them (e.g. Search): same set abbreviation + collector number.
    private func siblingVariants(of card: PokemonCard) async -> [PokemonCard] {
        let siblings = try? await cardRepository.cards(
            setAbbreviation: card.setAbbreviation,
            collectorNumber: card.collectorNumber.numerator,
            language: cardLanguage
        )
        let matching = (siblings ?? []).filter {
            FindCatalogPrintingsUseCase.isSamePhysicalPrinting($0, card)
        }
        return matching.isEmpty ? [card] : matching
    }

    /// Optimistic stepper: the count (and its badge) move on tap,
    /// persistence writes the absolute target, and a failure rolls
    /// the local count back instead of leaving a phantom copy.
    private func updateOwnership(
        for variant: PokemonCard,
        operation: OwnershipUpdateOperation,
        language: CardLanguage
    ) async {
        guard let cardOwnershipRepository else {
            return
        }
        let variantID = variant.identity.variantID
        let previous = ownershipsByVariantID[variantID]
        let delta = operation == .increment ? 1 : -1
        let updated = (previous ?? CardOwnership(variantID: variantID)).applying(
            delta: delta, language: language, catalogLanguage: cardLanguage
        )
        let target = updated.copiesCount
        guard target != (previous?.copiesCount ?? 0) else { return }
        isUpdatingOwnership = true
        errorMessage = nil
        if target > 0 {
            ownershipsByVariantID[variantID] = updated
        } else {
            ownershipsByVariantID.removeValue(forKey: variantID)
        }
        do {
            if target > 0 {
                try await cardOwnershipRepository.save(updated)
            } else {
                try await cardOwnershipRepository.deleteOwnership(for: variantID)
            }
            await trimPlacements(variantID: variantID, ownedCopies: target)
        } catch {
            if let previous {
                ownershipsByVariantID[variantID] = previous
            } else {
                ownershipsByVariantID.removeValue(forKey: variantID)
            }
            logger?.error("Failed updating ownership for variant \(variantID): \(error)")
            errorMessage = L10n.CardDetail.ownershipError
        }
        isUpdatingOwnership = false
    }

    /// Dated price-history capture from the sources already in use:
    /// stored TCGdex pricing here, CardTrader Zero in the quote path.
    private func capturePriceSnapshots(
        from pricing: CardPricing?,
        selection: MarketplaceCatalogSelection
    ) async {
        guard let pricing else { return }
        // A marketplace disabled for this catalog records no new
        // price history either; TCGplayer snapshots are unaffected.
        guard let card else { return }
        let rows = CardMarketPrintingProjection(card: card, variants: variants)
            .rows(from: pricing, selection: selection)
        let verifiedPricing = CardPricing(
            variantID: pricing.variantID, language: pricing.language,
            sourceProvider: pricing.sourceProvider, refreshedAt: pricing.refreshedAt,
            entries: rows.map(\.entry)
        )
        let snapshots = deepUseCase.snapshots(from: verifiedPricing)
        await appendSnapshots(snapshots)
    }

    private func appendSnapshots(_ snapshots: [PriceSnapshot]) async {
        guard let deepRepository, !snapshots.isEmpty else { return }
        do {
            try await deepRepository.appendPriceSnapshots(snapshots)
            mergeIntoPriceHistory(snapshots)
        } catch {
            logger?.warning("Price snapshot capture failed: \(error)")
        }
    }

    /// Snapshot variant IDs that belong to this card: TCGdex pricing
    /// is captured under the base printing ID, CardTrader Zero under
    /// this variant's ID (foil suffix included).
    private var priceHistoryVariantIDs: Set<String> {
        guard let card else { return [] }
        let variantID = card.identity.variantID
        let baseID = variantID.components(separatedBy: "__").first ?? variantID
        return Set(variants.map(\.identity.variantID) + [variantID, baseID])
    }

    private func loadPriceHistory() async {
        guard let deepRepository else {
            priceHistory = []
            return
        }
        do {
            let wanted = priceHistoryVariantIDs
            let snapshots = try await deepRepository.priceSnapshots()
            guard !Task.isCancelled, wanted == priceHistoryVariantIDs else { return }
            let captured = snapshots.filter {
                wanted.contains($0.variantID) && $0.amount.isFinite && $0.amount > 0
            }
            // Refresh may capture a real price while this archive is loading.
            // Merge instead of dropping a newly committed observation.
            var byID: [String: PriceSnapshot] = [:]
            for snapshot in captured + priceHistory where wanted.contains(snapshot.variantID) {
                byID[snapshot.id] = snapshot
            }
            priceHistory = byID.values.sorted { $0.capturedAt < $1.capturedAt }
        } catch {
            // Keep the selected printing's state on cancellation/failure.
            logger?.warning("Price history load failed: \(error)")
        }
    }

    private func mergeIntoPriceHistory(_ snapshots: [PriceSnapshot]) {
        let wanted = priceHistoryVariantIDs
        let known = Set(priceHistory.map(\.id))
        let fresh = snapshots.filter {
            wanted.contains($0.variantID) && $0.amount.isFinite && $0.amount > 0
                && !known.contains($0.id)
        }
        guard !fresh.isEmpty else { return }
        priceHistory = (priceHistory + fresh)
            .sorted { $0.capturedAt < $1.capturedAt }
    }

    private func trimPlacements(variantID: String, ownedCopies: Int) async {
        guard let deepRepository else { return }
        do {
            let placements = try await deepRepository.placements()
                .filter { $0.variantID == variantID }
            let trimmed = deepUseCase.trimmedToOwned(
                placements: placements, variantID: variantID,
                ownedCopies: ownedCopies
            )
            if trimmed != placements {
                try await deepRepository.savePlacements(trimmed, for: variantID)
            }
        } catch {
            logger?.warning("Placement trim failed: \(error)")
        }
    }

    private func sortedVariants(_ variants: [PokemonCard]) -> [PokemonCard] {
        variants.sorted { lhs, rhs in
            (lhs.foil?.sortPriority ?? 0) < (rhs.foil?.sortPriority ?? 0)
        }
    }
}

extension CardDetailViewModel {
    /// Switch the numbered printing, restoring the last selected finish
    /// when revisiting it. Ownership remains scoped to the exact variant.
    func selectReprint(_ group: CardPrintingGroup) {
        guard let current = printingGroups.first(where: { $0.id == group.id }) else { return }
        let preferred = selectedVariantByPrinting[current.id]
        let variant = current.variants.first { $0.identity.variantID == preferred } ?? current.representativeCard
        selectPrinting(variant)
    }

    func selectPrinting(_ printing: PokemonCard) {
        guard printing.identity.variantID != card?.identity.variantID,
              lensPrintings.contains(where: { $0.identity.variantID == printing.identity.variantID }) else { return }
        pricingRequest = nil
        cardTraderRequest = nil
        pricing = nil
        cardTraderOutcome = nil
        pricingErrorMessage = nil
        cardTraderErrorMessage = nil
        isLoadingPricing = false
        isLoadingCardTrader = false
        priceHistory = []
        deckUsages = []
        let printingID = CardPrintingIdentity(card: printing)
        variants = printingGroups.first { $0.id == printingID }?.variants ?? [printing]
        selectedVariantByPrinting[printingID] = printing.identity.variantID
        card = printing
    }

    func loadSelectedSupplementary() async {
        guard let card else { return }
        await loadDeckUsages(for: card)
        guard !Task.isCancelled, self.card?.identity.variantID == card.identity.variantID else { return }
        await loadPriceHistory()
    }

    private func relatedPrintings(of card: PokemonCard) async -> [PokemonCard] {
        do {
            return try await FindCatalogPrintingsUseCase().execute(for: card, in: cardRepository)
        } catch is CancellationError {
            return []
        } catch {
            logger?.warning("Failed loading related printings for \(card.id): \(error)")
            return []
        }
    }

    private func canonicalPrintings(_ printings: [PokemonCard], preferredSet: String) -> [PokemonCard] {
        let aliases = Set(printings.filter { !$0.identity.variantID.contains("__") }
            .flatMap { Self.legacyAliasIDs(for: $0) })
        var seen = Set<String>()
        return sortedVariants(printings.filter {
            !aliases.contains($0.identity.variantID) && seen.insert($0.identity.variantID).inserted
        })
        .sorted { lhs, rhs in
            if lhs.setCode != rhs.setCode {
                if lhs.setCode == preferredSet { return true }
                if rhs.setCode == preferredSet { return false }
                return lhs.setCode.localizedStandardCompare(rhs.setCode) == .orderedAscending
            }
            if lhs.collectorNumber.numerator != rhs.collectorNumber.numerator {
                return lhs.collectorNumber.numerator.localizedStandardCompare(rhs.collectorNumber.numerator) == .orderedAscending
            }
            let lhsFoil = lhs.foil?.sortPriority ?? 0
            let rhsFoil = rhs.foil?.sortPriority ?? 0
            return lhsFoil == rhsFoil ? lhs.identity.variantID < rhs.identity.variantID : lhsFoil < rhsFoil
        }
    }

}

private enum OwnershipUpdateOperation {
    case increment
    case decrement
}
