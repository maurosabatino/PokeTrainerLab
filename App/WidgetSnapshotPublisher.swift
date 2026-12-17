import Foundation
import PokeTrainerLabDomain
import WidgetKit

/// Publishes the active deck + its real record to the widget's App Group.
///
/// "Active deck" is the same deck Home features (the first deck returned by
/// the repository). The next league comes from the personal calendar when
/// the player recorded one, or from a future-dated match with an event
/// name; nothing is invented. Publishing is best-effort: a missing
/// App Group entitlement must never break the app, it only leaves the
/// widget in its empty state.
@MainActor
struct WidgetSnapshotPublisher {
    private let deckRepository: DeckRepository
    private let matchRepository: (any MatchRecordRepository)?
    private let personalEventRepository: PersonalEventRepository?
    private let store: WidgetSnapshotStore
    private let logger: AppLogger?

    init(
        deckRepository: DeckRepository,
        matchRepository: (any MatchRecordRepository)?,
        personalEventRepository: PersonalEventRepository? = nil,
        store: WidgetSnapshotStore = WidgetSnapshotStore(),
        logger: AppLogger? = nil
    ) {
        self.deckRepository = deckRepository
        self.matchRepository = matchRepository
        self.personalEventRepository = personalEventRepository
        self.store = store
        self.logger = logger
    }

    func refresh(now: Date = Date()) async {
        do {
            let decks = try await deckRepository.decks()
            let activeDeck = decks.first
            var statistics: MatchStatistics?
            var candidates: [WidgetLeagueCandidate] = []
            if let matchRepository {
                let matches = try await matchRepository.matches()
                if let activeDeck {
                    let deckMatches = matches.filter { $0.deckID == activeDeck.id }
                    statistics = ComputeMatchStatisticsUseCase().overall(matches: deckMatches)
                }
                candidates = matches.compactMap { match in
                    guard let event = match.event, match.playedAt > now else { return nil }
                    return WidgetLeagueCandidate(name: event, date: match.playedAt)
                }
            }
            if let personalEventRepository {
                let events = try await personalEventRepository.events()
                candidates += events
                    .filter { $0.startsAt > now }
                    .map { WidgetLeagueCandidate(name: $0.title, date: $0.startsAt) }
            }
            let snapshot = WidgetSnapshotBuilder.build(
                WidgetSnapshotBuilder.Input(
                    deckName: activeDeck?.name,
                    wins: statistics?.wins,
                    losses: statistics?.losses,
                    ties: statistics?.ties,
                    leagueCandidates: candidates,
                    now: now
                )
            )
            store.save(snapshot)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            logger?.warning("Widget snapshot publish failed: \(error)")
        }
    }
}
