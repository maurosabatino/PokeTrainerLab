import PokeTrainerLabDomain
import SwiftUI

/// League-day (v1.3) dependencies, injected once from the composition
/// root: the local store plus the existing repositories the day flow
/// reads (decks/variants to lock, calendar events to start from,
/// catalog for loan card picking) and writes (match tracker, so
/// tournament rounds land in per-variant statistics). Everything is
/// on-device; the feature makes no network calls.
struct LeagueDayWorkspace {
    let repository: LeagueDayRepository
    let deckRepository: DeckRepository
    let variantRepository: DeckVariantRepository?
    let matchRepository: MatchRecordRepository?
    let personalEventRepository: PersonalEventRepository
    let cardRepository: CardRepository
    let logger: AppLogger?
}

private struct LeagueDayWorkspaceKey: EnvironmentKey {
    static let defaultValue: LeagueDayWorkspace? = nil
}

extension EnvironmentValues {
    var leagueDayWorkspace: LeagueDayWorkspace? {
        get { self[LeagueDayWorkspaceKey.self] }
        set { self[LeagueDayWorkspaceKey.self] = newValue }
    }
}
