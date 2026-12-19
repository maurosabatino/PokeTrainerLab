import PokeTrainerLabDomain
import SwiftUI

/// Personal calendar dependencies, injected once from the composition root
/// so Home (entry + next event) and the calendar screen share one store.
struct PersonalCalendarWorkspace {
    let repository: PersonalEventRepository
    let reminderScheduler: any EventReminderScheduler
    let deckRepository: DeckRepository
    let logger: AppLogger?
}

private struct PersonalCalendarWorkspaceKey: EnvironmentKey {
    static let defaultValue: PersonalCalendarWorkspace? = nil
}

extension EnvironmentValues {
    var personalCalendarWorkspace: PersonalCalendarWorkspace? {
        get { self[PersonalCalendarWorkspaceKey.self] }
        set { self[PersonalCalendarWorkspaceKey.self] = newValue }
    }
}
