import XCTest
@testable import PokeTrainerLabDomain

final class PlanEventRemindersUseCaseTests: XCTestCase {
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

        XCTAssertEqual(plans.count, 1)
        XCTAssertEqual(plans.first?.eventID, planned.id)
        XCTAssertEqual(plans.first?.fireDate, now.addingTimeInterval(day))
        XCTAssertEqual(
            plans.first?.identifier,
            PlanEventRemindersUseCase.identifier(for: planned.id)
        )
    }

    func testNextEventIsSoonestFuture() {
        let day: TimeInterval = 24 * 60 * 60
        let next = PlanEventRemindersUseCase().nextEvent(events: [
            event(title: "Later", startsIn: 3 * day, leadTime: .none),
            event(title: "Past", startsIn: -day, leadTime: .none),
            event(title: "Soon", startsIn: day, leadTime: .none)
        ], now: now)

        XCTAssertEqual(next?.title, "Soon")
    }
}
