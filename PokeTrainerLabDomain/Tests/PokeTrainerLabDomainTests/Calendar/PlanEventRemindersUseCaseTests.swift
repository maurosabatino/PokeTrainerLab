import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class PlanEventRemindersUseCaseTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func event(
        title: String,
        startsIn interval: TimeInterval,
        leadTime: EventReminderLeadTime
    ) -> PersonalEvent {
        PersonalEvent(
            title: title,
            startsAt: now.addingTimeInterval(interval),
            reminderLeadTime: leadTime
        )
    }

    @Test
    func testPlansOnlyFutureOptInRemindersNotYetDue() {
        let day: TimeInterval = 24 * 60 * 60
        let planned = event(title: "League", startsIn: 2 * day, leadTime: .oneDay)
        let events = [
            planned,
            event(title: "No reminder", startsIn: 2 * day, leadTime: .none),
            event(title: "Past", startsIn: -day, leadTime: .oneHour),
            event(title: "Lead passed", startsIn: 30 * 60, leadTime: .oneHour)
        ]

        let plans = PlanEventRemindersUseCase().execute(.init(events: events, now: now))

        #expect((plans.count) == 1)
        #expect((plans.first?.eventID) == (planned.id))
        #expect((plans.first?.fireDate) == (now.addingTimeInterval(day)))
        #expect((plans.first?.identifier) == (PlanEventRemindersUseCase.identifier(for: planned.id)))
    }

    @Test
    func testNextEventIsSoonestFuture() {
        let day: TimeInterval = 24 * 60 * 60
        let next = PlanEventRemindersUseCase().nextEvent(events: [
            event(title: "Later", startsIn: 3 * day, leadTime: .none),
            event(title: "Past", startsIn: -day, leadTime: .none),
            event(title: "Soon", startsIn: day, leadTime: .none)
        ], now: now)

        #expect((next?.title) == "Soon")
    }
}
