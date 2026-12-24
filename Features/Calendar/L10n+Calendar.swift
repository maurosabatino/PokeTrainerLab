import Foundation
import PokeTrainerLabDomain

extension L10n {
    enum Calendar {
        static let title = String(localized: "calendar.title")
        static let liveActivityStart = String(localized: "calendar.live_activity.start")
        static let liveActivityInProgress = String(localized: "calendar.live_activity.in_progress")
        static let entrySubtitle = String(localized: "calendar.entry_subtitle")
        static let upcoming = String(localized: "calendar.upcoming")
        static let past = String(localized: "calendar.past")
        static let emptyTitle = String(localized: "calendar.empty_title")
        static let emptyDescription = String(localized: "calendar.empty_description")
        static let addEvent = String(localized: "calendar.add_event")
        static let editEvent = String(localized: "calendar.edit_event")
        static let eventTitle = String(localized: "calendar.event_title")
        static let kind = String(localized: "calendar.kind")
        static let kindLeague = String(localized: "calendar.kind_league")
        static let kindTournament = String(localized: "calendar.kind_tournament")
        static let kindOther = String(localized: "calendar.kind_other")
        static let startsAt = String(localized: "calendar.starts_at")
        static let location = String(localized: "calendar.location")
        static let notes = String(localized: "calendar.notes")
        static let deck = String(localized: "calendar.deck")
        static let noDeck = String(localized: "calendar.no_deck")
        static let reminder = String(localized: "calendar.reminder")
        static let reminderNone = String(localized: "calendar.reminder_none")
        static let reminderOneHour = String(localized: "calendar.reminder_one_hour")
        static let reminderOneDay = String(localized: "calendar.reminder_one_day")
        static let reminderOneWeek = String(localized: "calendar.reminder_one_week")
        static let reminderFooter = String(localized: "calendar.reminder_footer")
        static let reminderDenied = String(localized: "calendar.reminder_denied")
        static let loadError = String(localized: "calendar.load_error")
        static let saveError = String(localized: "calendar.save_error")
        static let delete = String(localized: "calendar.delete")
        static let nextEvent = String(localized: "calendar.next_event")
        static let localOnlyFooter = String(localized: "calendar.local_only_footer")

        static func kindName(_ kind: PersonalEventKind) -> String {
            switch kind {
            case .league: kindLeague
            case .tournament: kindTournament
            case .other: kindOther
            }
        }

        static func reminderName(_ leadTime: EventReminderLeadTime) -> String {
            switch leadTime {
            case .none: reminderNone
            case .oneHour: reminderOneHour
            case .oneDay: reminderOneDay
            case .oneWeek: reminderOneWeek
            }
        }

        static func reminderBody(_ startsAt: Date) -> String {
            let formatted = startsAt.formatted(date: .abbreviated, time: .shortened)
            return String(format: String(localized: "calendar.reminder_body"), formatted)
        }
    }
}
