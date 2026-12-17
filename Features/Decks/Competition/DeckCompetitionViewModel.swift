import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class DeckCompetitionViewModel {
    private(set) var matches: [MatchRecord] = []
    private(set) var assessments: [MatchupEntry] = []
    private(set) var variants: [DeckVariant] = []
    /// Set when the deck list changed after matches were recorded on the
    /// current variant. Nothing is created until the player confirms.
    private(set) var pendingProposal: DeckVariantProposal?
    private(set) var selectedVariantID: DeckVariant.ID?
    private(set) var globalStatistics: MatchStatistics = .empty
    private(set) var hasLoaded = false
    private(set) var isWorking = false
    private(set) var errorMessage: String?

    private let deck: Deck
    private let matchRepository: MatchRecordRepository
    private let matchupRepository: MatchupMatrixRepository
    private let variantRepository: DeckVariantRepository?
    private let resolveVariantUseCase = ResolveDeckVariantUseCase()
    private let statisticsUseCase = ComputeMatchStatisticsUseCase()
    private let logger: AppLogger?

    init(
        deck: Deck,
        matchRepository: MatchRecordRepository,
        matchupRepository: MatchupMatrixRepository,
        variantRepository: DeckVariantRepository? = nil,
        logger: AppLogger?
    ) {
        self.deck = deck
        self.matchRepository = matchRepository
        self.matchupRepository = matchupRepository
        self.variantRepository = variantRepository
        self.logger = logger
    }

    convenience init(
        deckID: Deck.ID,
        matchRepository: MatchRecordRepository,
        matchupRepository: MatchupMatrixRepository,
        logger: AppLogger?
    ) {
        self.init(
            deck: Deck(id: deckID, name: ""),
            matchRepository: matchRepository,
            matchupRepository: matchupRepository,
            variantRepository: nil,
            logger: logger
        )
    }

    var currentVariant: DeckVariant? {
        variants.first { $0.isCurrent && !$0.isArchived }
    }

    var selectedVariant: DeckVariant? {
        variants.first { $0.id == selectedVariantID } ?? currentVariant
    }

    /// Variants for the picker: current first, then newest, archived last.
    var selectableVariants: [DeckVariant] {
        variants.sorted { lhs, rhs in
            if lhs.isArchived != rhs.isArchived { return !lhs.isArchived }
            if lhs.isCurrent != rhs.isCurrent { return lhs.isCurrent }
            return lhs.createdAt > rhs.createdAt
        }
    }

    func matchCount(for variant: DeckVariant) -> Int {
        matches.filter { $0.deckVariantID == variant.id }.count
    }

    func parentVariant(of variant: DeckVariant) -> DeckVariant? {
        guard let parentID = variant.parentVariantID else { return nil }
        return variants.first { $0.id == parentID }
    }

    /// Deck-level aggregate across every variant.
    var statistics: MatchStatistics { statisticsUseCase.overall(matches: matches) }

    var selectedVariantMatches: [MatchRecord] {
        guard let selectedVariant else { return matches }
        return matches.filter { $0.deckVariantID == selectedVariant.id }
    }

    var selectedVariantStatistics: MatchStatistics {
        statisticsUseCase.overall(matches: selectedVariantMatches)
    }

    var selectedVariantFirstSecond: FirstSecondStatistics {
        statisticsUseCase.firstSecondSplit(matches: selectedVariantMatches)
    }

    @ObservationIgnored private var consistencyCache: (key: String, value: ConsistencyAnalytics)?

    /// Consistency aggregates for the selected variant, from its battle
    /// logs only. Excluded matches are counted inside the result. Cached
    /// because computing them re-parses every recorded log.
    var consistencyAnalytics: ConsistencyAnalytics {
        let selected = selectedVariantMatches
        let key = selected.map { "\($0.id.uuidString):\($0.effectiveBattleLogHash ?? "-")" }
            .joined(separator: ",")
        if let consistencyCache, consistencyCache.key == key {
            return consistencyCache.value
        }
        let value = ComputeConsistencyAnalyticsUseCase().execute(matches: selected)
        consistencyCache = (key, value)
        return value
    }

    /// Another recorded match with the same battle log, if any.
    func duplicateMatch(battleLogHash: String, excluding matchID: MatchRecord.ID) -> MatchRecord? {
        matches.first { $0.id != matchID && $0.effectiveBattleLogHash == battleLogHash }
    }

    var byArchetype: [(name: String, stats: MatchStatistics)] {
        statisticsUseCase.byOpponentArchetype(matches: selectedVariantMatches).entries
            .map { ($0.key.name, $0.value) }.sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
    }

    var byEvent: [(name: String, stats: MatchStatistics)] {
        statisticsUseCase.byEvent(matches: matches).entries
            .map { ($0.key, $0.value) }.sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
    }

    /// Descriptive A/B comparison of two variants, or `nil` when either
    /// side is missing or both pickers point at the same variant.
    func comparison(
        variantAID: DeckVariant.ID?,
        variantBID: DeckVariant.ID?
    ) -> VariantComparison? {
        guard let variantAID, let variantBID, variantAID != variantBID,
              let variantA = variants.first(where: { $0.id == variantAID }),
              let variantB = variants.first(where: { $0.id == variantBID }) else {
            return nil
        }
        return CompareDeckVariantsUseCase().execute(.init(
            variantA: variantA,
            matchesA: matches.filter { $0.deckVariantID == variantA.id },
            variantB: variantB,
            matchesB: matches.filter { $0.deckVariantID == variantB.id }
        ))
    }

    /// Slices for the CSV/PDF statistics export: every variant, the deck
    /// total, the selected variant split by opponent and first/second, and
    /// per-event totals. Labels are display-ready; scopes stay stable.
    func statisticsExportSlices() -> [ExportMatchStatisticsUseCase.Slice] {
        var slices: [ExportMatchStatisticsUseCase.Slice] = selectableVariants.map { variant in
            ExportMatchStatisticsUseCase.Slice(
                scope: .variant,
                label: variant.name,
                matches: matches.filter { $0.deckVariantID == variant.id }
            )
        }
        slices.append(.init(scope: .deck, label: deck.name, matches: matches))
        for group in byArchetype {
            slices.append(.init(
                scope: .opponentArchetype,
                label: group.name,
                matches: selectedVariantMatches.filter {
                    $0.opponentArchetype.normalized == DeckArchetype(name: group.name).normalized
                }
            ))
        }
        for group in byEvent {
            slices.append(.init(
                scope: .event,
                label: group.name,
                matches: matches.filter {
                    $0.event?.trimmingCharacters(in: .whitespacesAndNewlines) == group.name
                }
            ))
        }
        slices.append(.init(
            scope: .goingFirst,
            label: L10n.Decks.Competition.goingFirst,
            matches: selectedVariantMatches.filter { $0.wentFirst == true }
        ))
        slices.append(.init(
            scope: .goingSecond,
            label: L10n.Decks.Competition.goingSecond,
            matches: selectedVariantMatches.filter { $0.wentFirst == false }
        ))
        return slices
    }

    func selectVariant(_ variant: DeckVariant) {
        selectedVariantID = variant.id
    }

    func load() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            async let records = matchRepository.matches(deckID: deck.id)
            async let allRecords = matchRepository.matches()
            async let matrix = LoadDeckMatchupMatrixUseCase().execute(deckID: deck.id, repository: matchupRepository)
            let (loadedMatches, loadedAll, matrixResult) = try await (records, allRecords, matrix)
            try Task.checkCancellation()
            matches = loadedMatches
            globalStatistics = statisticsUseCase.overall(matches: loadedAll)
            assessments = matrixResult.entries
            if let variantRepository {
                try await resolveVariants(repository: variantRepository)
            }
            hasLoaded = true
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Could not load deck competition data: \(error)")
            errorMessage = L10n.Decks.Competition.loadError
        }
    }

    /// Maps the deck's current list to a variant, migrating legacy matches
    /// without a variant link onto the current variant. A changed list with
    /// recorded matches only produces a proposal, never a silent mutation.
    private func resolveVariants(repository: DeckVariantRepository) async throws {
        variants = try await repository.variants(deckID: deck.id)
        var counts: [DeckVariant.ID: Int] = [:]
        for match in matches {
            if let variantID = match.deckVariantID {
                counts[variantID, default: 0] += 1
            }
        }
        let resolution = resolveVariantUseCase.execute(DeckVariantResolutionInput(
            deck: deck,
            variants: variants,
            matchCountsByVariantID: counts
        ))
        switch resolution {
        case .reuse(let variant), .saveSilently(let variant):
            try await repository.save(variant)
            pendingProposal = nil
            variants = try await repository.variants(deckID: deck.id)
            try await migrateLegacyMatches(to: variant)
            selectedVariantID = variant.id
        case .proposalNeeded(let proposal):
            pendingProposal = proposal
            selectedVariantID = currentVariant?.id
        }
    }

    private func migrateLegacyMatches(to variant: DeckVariant) async throws {
        var migrated: [MatchRecord] = []
        for match in matches where match.deckVariantID == nil {
            let updated = match.assigningVariant(variant.id)
            try await matchRepository.save(updated)
            migrated.append(updated)
        }
        guard !migrated.isEmpty else { return }
        let migratedByID = Dictionary(uniqueKeysWithValues: migrated.map { ($0.id, $0) })
        matches = matches.map { migratedByID[$0.id] ?? $0 }
    }

    /// Confirms the pending proposal: creates the new variant for the
    /// current list and selects it. Old matches stay on their variant.
    func confirmProposal() async -> DeckVariant? {
        guard let pendingProposal, let variantRepository else { return nil }
        var created: DeckVariant?
        let saved = await mutate {
            let variant = pendingProposal.makeVariant()
            try await variantRepository.save(variant)
            variants = try await variantRepository.variants(deckID: deck.id)
            self.pendingProposal = nil
            selectedVariantID = variant.id
            created = variant
        }
        return saved ? created : nil
    }

    func save(_ match: MatchRecord, creatingProposedVariant: Bool = false) async -> Bool {
        await mutate {
            var record = match
            if creatingProposedVariant, let pendingProposal, let variantRepository {
                let variant = pendingProposal.makeVariant()
                try await variantRepository.save(variant)
                variants = try await variantRepository.variants(deckID: deck.id)
                self.pendingProposal = nil
                selectedVariantID = variant.id
                record = record.assigningVariant(variant.id)
            } else if record.deckVariantID == nil, let selectedVariant {
                record = record.assigningVariant(selectedVariant.id)
            }
            try await RecordMatchUseCase().execute(record, repository: matchRepository)
            matches.removeAll { $0.id == record.id }
            matches.append(record)
            matches.sort {
                if $0.playedAt != $1.playedAt { return $0.playedAt > $1.playedAt }
                return $0.id.uuidString < $1.id.uuidString
            }
            globalStatistics = statisticsUseCase.overall(matches: try await matchRepository.matches())
        }
    }

    func rename(_ variant: DeckVariant, to name: String, notes: String?) async {
        guard let variantRepository else { return }
        _ = await mutate {
            var renamed = variant
            renamed.name = name
            renamed.notes = notes
            try await variantRepository.save(renamed)
            variants = try await variantRepository.variants(deckID: deck.id)
        }
    }

    func setArchived(_ variant: DeckVariant, archived: Bool) async {
        guard let variantRepository, !variant.isCurrent || archived == false else { return }
        _ = await mutate {
            var updated = variant
            updated.archivedAt = archived ? Date() : nil
            try await variantRepository.save(updated)
            variants = try await variantRepository.variants(deckID: deck.id)
            if archived, selectedVariantID == variant.id {
                selectedVariantID = currentVariant?.id
            }
        }
    }

    /// Deletes a variant after explicit confirmation in the UI. Its matches
    /// keep the deck link and lose only the variant link.
    func deleteVariant(_ variant: DeckVariant) async {
        guard let variantRepository else { return }
        _ = await mutate {
            try await variantRepository.deleteVariant(id: variant.id)
            variants = try await variantRepository.variants(deckID: deck.id)
            matches = try await matchRepository.matches(deckID: deck.id)
            if selectedVariantID == variant.id {
                selectedVariantID = currentVariant?.id
            }
        }
    }

    func save(_ assessment: MatchupEntry) async -> Bool {
        await mutate {
            try await UpdateMatchupAssessmentUseCase().execute(assessment, repository: matchupRepository)
            assessments.removeAll {
                $0.id == assessment.id || $0.opponentArchetype.normalized == assessment.opponentArchetype.normalized
            }
            assessments.append(assessment)
            assessments.sort { $0.opponentArchetype.normalized < $1.opponentArchetype.normalized }
        }
    }

    func delete(_ match: MatchRecord) async {
        _ = await mutate {
            try await DeleteMatchUseCase().execute(matchID: match.id, repository: matchRepository)
            matches.removeAll { $0.id == match.id }
            globalStatistics = statisticsUseCase.overall(matches: try await matchRepository.matches())
        }
    }

    func delete(_ assessment: MatchupEntry) async {
        _ = await mutate {
            try await matchupRepository.deleteEntry(id: assessment.id)
            assessments.removeAll { $0.id == assessment.id }
        }
    }

    private func mutate(_ operation: () async throws -> Void) async -> Bool {
        guard hasLoaded, !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            try await operation()
            return true
        } catch {
            logger?.error("Could not update deck competition data: \(error)")
            errorMessage = L10n.Decks.Competition.writeError
            return false
        }
    }
}
