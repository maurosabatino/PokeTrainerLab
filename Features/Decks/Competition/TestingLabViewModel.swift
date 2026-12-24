import Foundation
import Observation
import PokeTrainerLabDomain

/// v1.2 Testing lab state for one deck: curated gauntlet targets with
/// coverage for the exact selected variant, a declared Limitless meta
/// sample for the descriptive diff, and quick result recording that lands
/// in the existing match tracker. Matches/variant come from the
/// competition model so the lab always describes the same selection.
@Observable
@MainActor
final class TestingLabViewModel {
    private(set) var targets: [GauntletTarget] = []
    private(set) var metaSnapshot: MetagameSnapshot?
    private(set) var metaDescriptor: MetaSampleDescriptor?
    private(set) var isLoadingMeta = false
    private(set) var metaFailed = false
    private(set) var seededCount: Int?
    private(set) var errorMessage: String?
    var selectedArchetypeName: String?

    let deck: Deck
    let format: DeckFormat
    private let model: DeckCompetitionViewModel
    private let gauntletRepository: any GauntletRepository
    private let matchRepository: MatchRecordRepository
    private let tournamentRepository: TournamentRepository?
    private let logger: AppLogger?
    private var publishedLists: [MetaPublishedList] = []

    init(
        deck: Deck, format: DeckFormat, model: DeckCompetitionViewModel,
        gauntletRepository: any GauntletRepository,
        matchRepository: MatchRecordRepository,
        tournamentRepository: TournamentRepository?,
        logger: AppLogger?
    ) {
        self.deck = deck
        self.format = format
        self.model = model
        self.gauntletRepository = gauntletRepository
        self.matchRepository = matchRepository
        self.tournamentRepository = tournamentRepository
        self.logger = logger
    }

    var selectedVariant: DeckVariant? { model.selectedVariant }
    var hasTournamentRepository: Bool { tournamentRepository != nil }

    var coverage: [GauntletCoverage] {
        ComputeGauntletCoverageUseCase().execute(
            targets: targets, matches: model.matches,
            deckID: deck.id, variantID: selectedVariant?.id
        )
    }

    /// Matches of the selected variant that carry a battle log, newest
    /// first: the AI game review candidates.
    var reviewableMatches: [MatchRecord] {
        model.matches
            .filter { match in
                (selectedVariant == nil || match.deckVariantID == selectedVariant?.id)
                    && !(match.battleLog ?? "").isEmpty
            }
            .sorted { $0.playedAt > $1.playedAt }
    }

    var archetypeOptions: [String] {
        metaSnapshot?.archetypes.map(\.name) ?? []
    }

    var metaDiff: MetaDeckDiff? {
        guard let metaDescriptor, let selectedArchetypeName,
              !selectedArchetypeName.isEmpty else { return nil }
        let entries = selectedVariant?.entries ?? DeckVariant.entries(for: deck)
        return ComputeMetaDeckDiffUseCase().execute(
            variantEntries: entries,
            archetypeName: selectedArchetypeName,
            publishedLists: publishedLists,
            descriptor: metaDescriptor
        )
    }

    func loadTargets() async {
        do {
            targets = try await gauntletRepository.targets(deckID: deck.id)
        } catch {
            logger?.error("TestingLab could not load gauntlet targets: \(error)")
            errorMessage = L10n.Decks.Competition.loadError
        }
    }

    func addTarget(name: String, targetGames: Int) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        await mutate {
            try await gauntletRepository.save(GauntletTarget(
                deckID: deck.id, archetypeName: trimmed, targetGames: targetGames
            ))
        }
    }

    func adjustTarget(_ target: GauntletTarget, by delta: Int) async {
        var updated = target
        updated.targetGames = min(
            max(target.targetGames + delta, GauntletTarget.targetGamesRange.lowerBound),
            GauntletTarget.targetGamesRange.upperBound
        )
        await mutate { try await gauntletRepository.save(updated) }
    }

    func deleteTarget(_ target: GauntletTarget) async {
        await mutate { try await gauntletRepository.deleteTarget(id: target.id) }
    }

    /// Records a gauntlet result in the match tracker, linked to the
    /// exact variant under test, then reloads the competition model so
    /// statistics and coverage agree everywhere.
    func recordResult(against target: GauntletTarget, outcome: MatchOutcome) async {
        do {
            try await RecordMatchUseCase().execute(
                MatchRecord(
                    deckID: deck.id, deckVariantID: selectedVariant?.id,
                    opponentArchetype: DeckArchetype(name: target.archetypeName),
                    outcome: outcome, format: format
                ),
                repository: matchRepository
            )
            await model.load()
        } catch {
            logger?.error("TestingLab could not record gauntlet result: \(error)")
            errorMessage = L10n.Decks.Competition.writeError
        }
    }

    /// Seeds the gauntlet from the loaded meta sample: top archetypes by
    /// observed share, existing targets untouched. The share is stored
    /// with the target as a dated observation.
    func seedGauntletFromMeta(limit: Int = 8, targetGames: Int = 5) async {
        guard let metaSnapshot, metaSnapshot.players > 0 else { return }
        let existing = Set(targets.map(\.normalizedArchetype))
        var added = 0
        do {
            for archetype in metaSnapshot.archetypes.prefix(limit)
            where !existing.contains(archetype.name.normalizedForSearch) {
                try await gauntletRepository.save(GauntletTarget(
                    deckID: deck.id, archetypeName: archetype.name,
                    targetGames: targetGames,
                    metaSharePercent: metaSnapshot.share(players: archetype.players) * 100,
                    source: .meta
                ))
                added += 1
            }
            seededCount = added
            await loadTargets()
        } catch {
            logger?.error("TestingLab could not seed gauntlet: \(error)")
            errorMessage = L10n.Decks.Competition.writeError
        }
    }

    /// Loads the declared meta sample: largest Limitless events of the
    /// last 30 days for the deck format (same sampling as the metagame
    /// screen), keeping published decklists for the diff. Failure is
    /// declared, never replaced with invented meta data.
    func loadMeta(now: Date = Date()) async {
        guard let tournamentRepository, !isLoadingMeta else { return }
        isLoadingMeta = true
        metaFailed = false
        defer { isLoadingMeta = false }
        let windowStart = now.addingTimeInterval(-30 * 24 * 60 * 60)
        do {
            var events = try await tournamentRepository
                .tournaments(format: tournamentFormat, page: 1).events
            if (events.last?.date ?? now) >= windowStart {
                let second = try? await tournamentRepository
                    .tournaments(format: tournamentFormat, page: 2)
                events += second?.events ?? []
            }
            var seen = Set<Tournament.ID>()
            let candidates = events
                .filter { (windowStart...now).contains($0.date) && seen.insert($0.id).inserted }
                .sorted { ($0.players, $0.date) > ($1.players, $1.date) }
                .prefix(18)
            var samples: [(event: Tournament, standings: [TournamentStanding])] = []
            for event in candidates where samples.count < 12 {
                try Task.checkCancellation()
                if let standings = try? await tournamentRepository.standings(tournamentID: event.id),
                   standings.contains(where: { $0.placing != nil }) {
                    samples.append((event, standings))
                }
            }
            guard !samples.isEmpty else {
                metaFailed = true
                return
            }
            let snapshot = BuildMetagameUseCase().execute(
                samples: samples, requestedEvents: min(candidates.count, 12)
            )
            metaSnapshot = snapshot
            publishedLists = samples.flatMap(\.standings).compactMap { standing in
                guard let name = standing.archetypeName, !standing.decklist.isEmpty else {
                    return nil
                }
                return MetaPublishedList(
                    archetypeName: name,
                    entries: standing.decklist.map {
                        MetaListEntry(cardName: $0.name, section: $0.section, quantity: $0.quantity)
                    }
                )
            }
            let dates = samples.map(\.event.date).sorted()
            metaDescriptor = MetaSampleDescriptor(
                format: format,
                windowStart: dates.first ?? windowStart,
                windowEnd: dates.last ?? now,
                eventCount: samples.count,
                sampledPlayers: snapshot.players
            )
            if selectedArchetypeName == nil {
                selectedArchetypeName = snapshot.archetypes.first?.name
            }
        } catch is CancellationError {
            return
        } catch {
            logger?.error("TestingLab meta load failed: \(error)")
            metaFailed = true
        }
    }

    private var tournamentFormat: TournamentFormat {
        switch format {
        case .standard, .unlimited: .standard
        case .expanded: .expanded
        }
    }

    private func mutate(_ operation: () async throws -> Void) async {
        errorMessage = nil
        do {
            try await operation()
            await loadTargets()
        } catch {
            logger?.error("TestingLab write failed: \(error)")
            errorMessage = L10n.Decks.Competition.writeError
        }
    }
}
