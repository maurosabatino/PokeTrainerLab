import Foundation
import Observation
import Security
import PokeTrainerLabData
import PokeTrainerLabDomain

struct MacPrinting: Identifiable, Hashable, Sendable {
    let representative: CardSummary
    let variants: [CardSummary]
    var id: CardPrintingIdentity { .init(summary: representative) }

    static func group(_ rows: [CardSummary]) -> [Self] {
        let groups = Dictionary(grouping: rows, by: CardPrintingIdentity.init(summary:))
        return groups.values.compactMap { variants in
            let sorted = variants.sorted { a, b in
                func rank(_ card: CardSummary) -> Int {
                    let type = card.foil?.normalizedType
                    if type == nil || ["normal", "regular", "non-foil"].contains(type ?? "") { return 0 }
                    if ["holo", "holofoil", "holographic"].contains(type ?? "") { return 1 }
                    return 2
                }
                return (rank(a), a.foil?.sortPriority ?? 0, a.id) < (rank(b), b.foil?.sortPriority ?? 0, b.id)
            }
            return sorted.first.map { Self(representative: $0, variants: sorted) }
        }.sorted {
            let a = $0.representative, b = $1.representative
            if a.setCode != b.setCode { return a.setCode < b.setCode }
            if a.collectorNumber != b.collectorNumber { return a.collectorNumber.precedes(b.collectorNumber) }
            return a.id < b.id
        }
    }
}

@MainActor @Observable
final class MacWorkspaceModel {
    enum Destination: Hashable {
        case home, collection, decks, market, competition, pokedex
        case expansion(CardSet), pocket(String)
    }

    struct SeriesGroup: Identifiable {
        let series: Series
        let sets: [CardSet]
        var id: String { series.id }
    }

    struct Detail: Sendable {
        let card: PokemonCard
        let variants: [PokemonCard]
        let reprints: [PokemonCard]
        let priceRows: [CardMarketPrintingProjection.Row]
    }

    private(set) var groups: [CardLanguage: [SeriesGroup]] = [:]
    private(set) var pocketSections: [PocketSeriesSection] = []
    private(set) var pocketSet: PocketSet?
    private(set) var cards: [MacPrinting] = []
    private(set) var decks: [Deck] = []
    private(set) var ownership: [String: CardOwnership] = [:]
    private(set) var loading = true
    private(set) var loadingSelection = false
    private(set) var error: String?
    var selectionError: String?
    private(set) var counts: [String: Int] = [:]
    private(set) var writing = false
    private(set) var cloudPlan: UserDataBootstrapPlan?
    private(set) var cloudBusy = false
    private(set) var cloudError: String?
    private(set) var cloudResult: UserDataBootstrapResult?
    private(set) var cloudSyncStatus: UserDataSyncStatus = .off
    private(set) var cloudSyncEnabled = false
    var cloudSyncStatusText: String {
        switch cloudSyncStatus {
        case .off: "Sincronizzazione disattivata"
        case .idle(let date): date.map { "Ultima sincronizzazione: \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "Sincronizzazione attiva"
        case .syncing: "Sincronizzazione in corso"
        case .failed(let reason): reason
        case .unavailable(let reason): "iCloud non disponibile: \(reason.rawValue)"
        }
    }
    var cloudCanEnableSync: Bool {
        guard let report = cloudPlan?.report else { return false }
        return report.legacyOwnershipAliases == 0 && report.unknownCatalogVariants == 0 && report.invalidRecords == 0
            && report.mismatchedDecks == 0 && report.mismatchedOwnership == 0 && report.localOnlyDecks == 0
            && report.localOnlyOwnership == 0 && report.importableDecks == 0 && report.importableOwnership == 0
    }
    private var services: Services?
    private var startInProgress = false
    private let pocket = BundledPocketCatalogRepository()

    private struct Services: Sendable {
        let cards: any CardRepository
        let sets: any CardSetRepository
        let decks: FileDeckRepository
        let ownership: any CardOwnershipRepository
        let pricing: any CardPricingRepository
        let priceProvider: TCGDexCardPricingProvider
        let collectionImport: GRDBCollectionImportRepository
        let database: AppDatabase
        let sync: UserDataSyncEngineImpl

        static func open() async throws -> Services {
            let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
                .appendingPathComponent("PokeTrainerLabMac", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let database = try AppDatabase.onDisk(at: root.appendingPathComponent("catalog.sqlite"))
            _ = try await CatalogSnapshotSeeder.refreshBundledIfNeeded(in: database)
            let decks = FileDeckRepository(fileURL: root.appendingPathComponent("Decks/decks.json"))
            // No sync on a recovered database, and no unsupported kind can
            // upload or infer deletions from this Mac feature set.
            let sync = UserDataSyncEngineImpl(provider: CloudKitUserDataSyncProvider(),
                repositories: .init(deck: decks, deckNote: nil, ownership: database.recovery == nil ? database.cardOwnershipRepository : nil,
                                    match: nil, matchup: nil, variant: nil, profile: nil),
                stateStore: UserDefaultsUserDataSyncStateStore(), ownershipCatalog: database, requireEquivalentFirstSync: true)
            return Services(cards: database.cardRepository, sets: database.cardSetRepository,
                            decks: decks,
                            ownership: database.cardOwnershipRepository, pricing: database.cardPricingRepository,
                            priceProvider: TCGDexCardPricingProvider(repository: database.cardPricingRepository),
                            collectionImport: GRDBCollectionImportRepository(database: database,
                                deepCollectionRepository: FileDeepCollectionRepository(fileURL: root.appendingPathComponent("Collection/ledger.json"))),
                            database: database, sync: sync)
        }
    }

    func start() async {
        guard services == nil, !startInProgress else { return }
        startInProgress = true; loading = true; error = nil
        defer { startInProgress = false; loading = false }
        do {
            let opened = try await Task.detached(priority: .userInitiated) { try await Services.open() }.value
            var catalog: [CardLanguage: [SeriesGroup]] = [:]
            for language in [CardLanguage.italian, .japanese] {
                let rows = try await opened.sets.setsBySeries(language: language)
                catalog[language] = rows.sorted { $0.0.sortOrder > $1.0.sortOrder }.map {
                    SeriesGroup(series: $0.0, sets: $0.1.sorted { ($0.releaseDate ?? "", $0.sortOrder) > ($1.releaseDate ?? "", $1.sortOrder) })
                }
            }
            let counts = try await opened.database.cardCountByLanguage()
            let owned = try await opened.ownership.ownerships().dictionaryByVariantID()
            let decks = try await opened.decks.decks()
            try Task.checkCancellation()
            self.counts = counts; groups = catalog; ownership = owned; self.decks = decks
            services = opened
            await refreshCloudStatus()
            do { pocketSections = try await pocket.catalogSummaries().sections() }
            catch { selectionError = error.localizedDescription }
        } catch is CancellationError {} catch { self.error = error.localizedDescription }
    }

    func load(_ destination: Destination?, preserveContent: Bool = false) async {
        if !preserveContent { cards = []; pocketSet = nil }
        selectionError = nil; loadingSelection = false
        guard let services, let destination else { return }
        loadingSelection = true
        defer { if !Task.isCancelled { loadingSelection = false } }
        do {
            let rows: [CardSummary]
            switch destination {
            case let .expansion(set): rows = try await services.cards.cardSummaries(set: set)
            case .collection, .market:
                rows = try await services.cards.cardSummaries(variantIDs: ownership.values.filter(\.isOwned).map(\.id))
            case .decks:
                let decks = try await services.decks.decks()
                try Task.checkCancellation(); self.decks = decks; return
            case let .pocket(code):
                let set = try await pocket.set(code: code)
                try Task.checkCancellation(); pocketSet = set; return
            default: return
            }
            let grouped = await Task.detached(priority: .userInitiated) { MacPrinting.group(rows) }.value
            try Task.checkCancellation(); cards = grouped
        } catch is CancellationError {} catch {
            if !Task.isCancelled { selectionError = error.localizedDescription }
        }
    }

    func detail(for summary: CardSummary, cardmarket: Bool) async throws -> Detail? {
        guard let services else { return nil }
        let card = try await services.cards.cardForBrowsing(id: summary.id, language: summary.language)
        let all = try await FindCatalogPrintingsUseCase().execute(for: card, in: services.cards)
        try Task.checkCancellation()
        let variants = CardPrintingGroup.grouped([card] + all).first(where: { $0.id == CardPrintingIdentity(card: card) })?.variants ?? [card]
        let reprints = CardPrintingGroup.grouped(all).filter { $0.id != CardPrintingIdentity(card: card) }.map(\.representativeCard)
        let baseID = "\(card.setCode)-\(card.collectorNumber.numerator)_\(card.language.identifier)"
        let pricing = try? await services.pricing.pricing(for: baseID)
        let rows = CardMarketPrintingProjection(card: card, variants: variants).rows(
            from: pricing, selection: MarketplaceCatalogSelection(isCardTraderEnabled: false, isCardmarketEnabled: cardmarket))
        try Task.checkCancellation()
        return Detail(card: card, variants: variants, reprints: reprints, priceRows: rows)
    }

    private static func hasCloudEntitlement() -> Bool {
        guard let task = SecTaskCreateFromSelf(nil),
              let containers = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-container-identifiers" as CFString, nil) as? [String],
              let services = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-services" as CFString, nil) as? [String] else { return false }
        return containers.contains(CloudKitUserDataSyncProvider.containerIdentifier) && services.contains("CloudKit")
    }

    /// Explicit action only. Reports are aggregates; neither the private
    /// payloads nor CloudKit account identifiers are exported.
    func prepareCloudPreview() async {
        guard let services, !cloudBusy, !writing else { return }
        cloudBusy = true; defer { cloudBusy = false }
        cloudError = nil; cloudPlan = nil
        do {
            guard Self.hasCloudEntitlement() else {
                throw MacCloudPreviewError.unsigned
            }
            let localDecks = try await services.decks.decks()
            let localOwnership = try await services.ownership.ownerships()
            let ids = try await services.database.catalogVariantIDs()
            let reader = UserDataReadOnlyBootstrap(provider: CloudKitReadOnlySnapshotProvider())
            let plan = try await reader.preview(localDecks: localDecks, localOwnership: localOwnership, catalogVariantIDs: ids,
                                                catalogRepository: services.cards, database: services.database)
            try Task.checkCancellation()
            cloudPlan = plan
            try writeCloudDiagnostic(report: plan.report, error: nil)
        } catch {
            if Task.isCancelled { return }
            cloudError = error.localizedDescription
            try? writeCloudDiagnostic(report: nil, error: error.localizedDescription)
        }
    }

    func importCloudMissing() async {
        guard let services, let plan = cloudPlan, !cloudBusy, !writing else { return }
        cloudBusy = true; writing = true
        do {
            cloudResult = try await UserDataReadOnlyBootstrap.importMissing(plan, deckRepository: services.decks, database: services.database)
            ownership = try await services.ownership.ownerships().dictionaryByVariantID()
            decks = try await services.decks.decks()
        } catch { cloudError = error.localizedDescription }
        writing = false; cloudBusy = false
        if cloudError == nil { await prepareCloudPreview() }
    }

    private(set) var normalizedCloudAliasCount: Int?

    /// Separate user-authorized operation, not part of read-only preview.
    func normalizeCloudOwnershipAliases() async {
        guard let services, !cloudBusy, !writing else { return }
        cloudBusy = true; writing = true; cloudError = nil
        do {
            guard Self.hasCloudEntitlement() else { throw MacCloudPreviewError.unsigned }
            normalizedCloudAliasCount = try await CloudKitUserDataSyncProvider().normalizeOwnershipAliases(in: services.database)
        } catch { cloudError = error.localizedDescription }
        cloudBusy = false; writing = false
        if cloudError == nil { await prepareCloudPreview() }
        else { try? writeCloudDiagnostic(report: nil, error: cloudError) }
    }

    /// Explicit controls share the same engine as the automatic driver.
    /// The engine guards account identity and conditional local/cloud writes.
    func syncCloudUserData(enable: Bool? = nil) async {
        guard let services, !cloudBusy, !writing else { return }
        if enable == true && !cloudCanEnableSync { return }
        cloudBusy = true; writing = true; cloudError = nil
        if enable == false {
            cloudSyncStatus = await services.sync.setEnabled(false)
        } else if Self.hasCloudEntitlement(), services.database.recovery == nil {
            cloudSyncStatus = .syncing
            if enable == true { cloudSyncStatus = await services.sync.setEnabled(true) }
            else { cloudSyncStatus = await services.sync.syncNow() }
            do {
                ownership = try await services.ownership.ownerships().dictionaryByVariantID()
                decks = try await services.decks.decks()
            } catch { cloudError = error.localizedDescription }
        } else { cloudError = "Firma CloudKit o database locale non disponibile." }
        await refreshCloudStatus()
        if case .failed(let message) = cloudSyncStatus { cloudError = message }
        cloudBusy = false; writing = false
        if cloudError == nil { await prepareCloudPreview() }
        else { try? writeCloudDiagnostic(report: nil, error: cloudError) }
    }

    func runAutomaticSync(pushDelegate: MacUserDataPushDelegate) async {
        guard let services, Self.hasCloudEntitlement(), services.database.recovery == nil else { return }
        pushDelegate.configure(engine: services.sync)
        await AutomaticUserDataSync(engine: services.sync, database: services.database, logger: ConsoleAppLogger()).run()
    }

    func refreshCloudStatus() async {
        guard let services else { return }
        cloudSyncStatus = await services.sync.status()
        cloudSyncEnabled = await services.sync.isEnabled()
    }

    func configurePush(_ delegate: MacUserDataPushDelegate) {
        guard !ProcessInfo.processInfo.arguments.contains("--icloud-readonly-preview"),
              !ProcessInfo.processInfo.arguments.contains("--icloud-normalize-ownership"),
              !ProcessInfo.processInfo.arguments.contains("--icloud-enable-sync"),
              let services, Self.hasCloudEntitlement(), services.database.recovery == nil else { return }
        delegate.configure(engine: services.sync)
    }

    func refreshCloudProjection(destination: Destination?) async {
        guard let services else { return }
        do {
            let newOwnership = try await services.ownership.ownerships().dictionaryByVariantID()
            let newDecks = try await services.decks.decks()
            try Task.checkCancellation()
            let ownershipChanged = ownership != newOwnership
            if ownershipChanged { ownership = newOwnership }
            if decks != newDecks { decks = newDecks }
            cloudPlan = nil
            if ownershipChanged, destination == .collection || destination == .market {
                await load(destination, preserveContent: true)
            }
        } catch is CancellationError {} catch { cloudError = error.localizedDescription }
    }

    private struct CloudDiagnostic: Codable {
        let checkedAt: Date
        let environment: String
        let status: String
        let report: UserDataBootstrapReport?
        let error: String?
        let syncStatus: String
    }
    private func writeCloudDiagnostic(report: UserDataBootstrapReport?, error: String?) throws {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true).appendingPathComponent("PokeTrainerLabMac")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let diagnostic = CloudDiagnostic(checkedAt: Date(), environment: "Development",
                                         status: error == nil ? "read-only" : "failed", report: report, error: error, syncStatus: cloudSyncStatusText)
        try encoder.encode(diagnostic).write(to: root.appendingPathComponent("CloudPreview.json"), options: .atomic)
    }

    private enum MacCloudPreviewError: LocalizedError {
        case unsigned
        var errorDescription: String? { "Questa build non dispone della firma CloudKit. Usa make mac-cloud-build." }
    }

    func refreshPrice(for summary: CardSummary) async throws {
        guard let services, summary.sourceProvider == .tcgDex else { return }
        let remoteID = "\(summary.setCode)-\(summary.collectorNumber.numerator)"
        _ = try await services.priceProvider.refreshPricing(cardID: remoteID, language: summary.language)
    }

    func prepareCollectionImport(url: URL) async throws -> CollectionImportPlan? {
        guard let services else { return nil }
        let parsed = try await Task.detached(priority: .userInitiated) { try CollectionCSVFileLoader().load(url) }.value
        return try await services.collectionImport.prepare(parsed, internationalLanguage: .italian)
    }

    func applyCollectionImport(_ plan: CollectionImportPlan) async throws {
        guard let services, !writing else { return }
        writing = true; defer { writing = false }
        try await services.collectionImport.apply(plan)
        ownership = try await services.ownership.ownerships().dictionaryByVariantID()
        await load(.collection)
    }

    func copies(_ card: CardSummary) -> Int {
        ownership[card.id]?.copiesCount ?? 0
    }

    func adjust(_ card: CardSummary, delta: Int) async {
        guard let services, !writing else { return }
        writing = true; defer { writing = false }
        do {
            let previous = try await services.ownership.ownership(for: card.id) ?? CardOwnership(variantID: card.id)
            let next = previous.applying(delta: delta, language: card.language, catalogLanguage: card.language)
            if next.isOwned { try await services.ownership.save(next); ownership[card.id] = next }
            else { try await services.ownership.deleteOwnership(for: card.id); ownership.removeValue(forKey: card.id) }
        } catch { selectionError = error.localizedDescription }
    }

    func deckCards(_ deck: Deck) async throws -> [CardSummary] {
        guard let services else { return [] }
        return try await services.cards.cardSummaries(variantIDs: deck.cards.map(\.variantID))
    }

    func deckCatalog(query: String, deck: Deck) async throws -> [PokemonCard] {
        guard let services, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let summaries = try await services.cards.cardSummaries(language: .italian)
        let matching = await Task.detached(priority: .userInitiated) {
            let reference = CardPrintingSearchReference(query)
            let known = reference.flatMap { candidate in summaries.contains { candidate.matchesSet(code: $0.setCode, abbreviation: $0.setAbbreviation) } ? candidate : nil }
            return summaries.filter { card in
                known.map { $0.matches(card) } ?? (card.name.localizedStandardContains(query) || card.collectorNumber.full == query)
            }.prefix(180).map(\.id)
        }.value
        try Task.checkCancellation()
        let result = try await services.cards.cards(variantIDs: Set(matching), deckLimitIDs: [], functionalCardIDs: [])
        let legal = DeckPrintingLegality(format: .standard, catalog: result)
        return result.filter { legal.isLegal($0) }.sorted { $0.name < $1.name }
    }

    func replacement(for entry: DeckCard, deck: Deck) async throws -> ([PokemonCard], [DeckReplacementCandidate]) {
        guard let services else { return ([], []) }
        let source = try await services.cards.card(id: entry.variantID, language: .italian)
        let cards = try await FindCatalogPrintingsUseCase().execute(for: source, in: services.cards)
        let catalog = [source] + cards
        let legal = DeckPrintingLegality(format: .standard, catalog: catalog)
        return (catalog, ReplaceDeckPrintingUseCase().candidates(for: entry, in: deck, catalog: catalog, ownership: ownership, legality: legal))
    }

    func importDeck(text: String, into deck: Deck) async throws -> (Deck, Int) {
        guard let services else { return (deck, 0) }
        let parsed = ParseDeckImportUseCase().execute(text: text)
        let result = try await ResolveDeckImportLinesUseCase().execute(lines: parsed.lines, repository: services.cards, language: .italian)
        let unresolved = result.issues.compactMap { issue -> DeckImportLine? in
            switch issue {
            case let .setNotInCatalog(line), let .cardNotFound(line): return line
            case .nameMismatch: return nil
            }
        }
        let imported = BuildDeckFromResolvedImportUseCase().execute(name: deck.name, resolvedLines: result.resolvedLines, unresolvedLines: unresolved)
        var updated = deck
        updated.cards = imported.cards
        updated.unresolvedImportLines = imported.unresolvedImportLines
        return (updated, result.issues.count + parsed.ignoredLines.count + parsed.warnings.count)
    }

    func fullDeckCards(_ deck: Deck) async throws -> [PokemonCard] {
        guard let services else { return [] }
        return try await services.cards.cards(variantIDs: Set(deck.cards.map(\.variantID)), deckLimitIDs: [], functionalCardIDs: [])
    }

    func save(_ session: DeckEditingSession, new: Bool) async throws {
        guard let services, !writing else { throw CocoaError(.fileWriteUnknown) }
        writing = true; defer { writing = false }
        try await services.decks.replace(session.draft, expected: new ? nil : session.original)
        decks = try await services.decks.decks()
    }
}
