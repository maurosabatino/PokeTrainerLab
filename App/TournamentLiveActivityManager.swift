import ActivityKit
import Foundation
import PokeTrainerLabDomain

/// Starts/ends the tournament Live Activity. Nil-safe by design: when
/// Live Activities are disabled in Settings, unsupported, or the request
/// fails, it logs and returns false instead of crashing or pretending.
@MainActor
struct TournamentLiveActivityManager {
    let logger: AppLogger?

    @discardableResult
    func start(eventTitle: String, deckName: String?, startsAt: Date, phase: String) async -> Bool {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            logger?.warning("Live Activity not enabled by user")
            return false
        }
        for activity in Activity<TournamentLiveActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        let attributes = TournamentLiveActivityAttributes(
            eventTitle: eventTitle, startsAt: startsAt
        )
        let state = TournamentLiveActivityAttributes.ContentState(
            deckName: deckName, wins: 0, losses: 0, ties: 0, phase: phase
        )
        do {
            _ = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: startsAt.addingTimeInterval(12 * 3_600))
            )
            return true
        } catch {
            logger?.error("Live Activity start failed: \(error)")
            return false
        }
    }

    func endAll() async {
        for activity in Activity<TournamentLiveActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
