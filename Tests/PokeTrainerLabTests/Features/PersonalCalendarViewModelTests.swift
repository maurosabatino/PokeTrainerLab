import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

@MainActor
final class PersonalCalendarViewModelTests: XCTestCase {
    func testSaveEditDeleteAndReminderReschedule() async {
        let repository = InMemoryPersonalEventRepository()
        let scheduler = FakeReminderScheduler(granted: true)
        let model = PersonalCalendarViewModel(
            repository: repository,
            reminderScheduler: scheduler
        )
        let event = PersonalEvent(
            title: "League night",
            startsAt: Date().addingTimeInterval(2 * 24 * 60 * 60),
            reminderLeadTime: .oneDay
        )

        let saved = await model.save(event)
        XCTAssertTrue(saved)
        XCTAssertEqual(model.upcomingEvents.map(\.title), ["League night"])
        XCTAssertEqual(model.nextEvent?.id, event.id)
        XCTAssertEqual(scheduler.rescheduleCount, 1)
        XCTAssertFalse(model.reminderDenied)

        var edited = event
        edited.title = "League Cup"
        let editedSaved = await model.save(edited)
        XCTAssertTrue(editedSaved)
        XCTAssertEqual(model.events.count, 1)
        XCTAssertEqual(model.events.first?.title, "League Cup")

        await model.delete(edited)
        XCTAssertTrue(model.events.isEmpty)
        XCTAssertEqual(scheduler.rescheduleCount, 3)
    }

    func testDeniedNotificationsSaveEventWithoutReminder() async {
        let model = PersonalCalendarViewModel(
            repository: InMemoryPersonalEventRepository(),
            reminderScheduler: FakeReminderScheduler(granted: false)
        )
        let event = PersonalEvent(
            title: "Tournament",
            kind: .tournament,
            startsAt: Date().addingTimeInterval(24 * 60 * 60),
            reminderLeadTime: .oneHour
        )

        let saved = await model.save(event)

        XCTAssertTrue(saved)
        XCTAssertTrue(model.reminderDenied)
        XCTAssertEqual(model.events.first?.reminderLeadTime, EventReminderLeadTime.none)
    }

    func testBlankTitleIsRejected() async {
        let model = PersonalCalendarViewModel(repository: InMemoryPersonalEventRepository())
        let saved = await model.save(PersonalEvent(title: "  ", startsAt: Date()))
        XCTAssertFalse(saved)
        XCTAssertTrue(model.events.isEmpty)
    }
}

private actor InMemoryPersonalEventRepository: PersonalEventRepository {
    private var stored: [PersonalEvent] = []

    func events() -> [PersonalEvent] {
        stored.sorted { $0.startsAt < $1.startsAt }
    }

    func save(_ event: PersonalEvent) {
        stored.removeAll { $0.id == event.id }
        stored.append(event)
    }

    func delete(id: PersonalEvent.ID) {
        stored.removeAll { $0.id == id }
    }
}

private final class FakeReminderScheduler: EventReminderScheduler, @unchecked Sendable {
    let granted: Bool
    private(set) var rescheduleCount = 0

    init(granted: Bool) {
        self.granted = granted
    }

    func requestAuthorization() async -> Bool { granted }

    func reschedule(events: [PersonalEvent], now: Date) async {
        rescheduleCount += 1
    }
}
