import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLab

@MainActor
@Suite(.serialized)
final class PersonalCalendarViewModelTests {
    @Test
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
        #expect(saved)
        #expect((model.upcomingEvents.map(\.title)) == ["League night"])
        #expect((model.nextEvent?.id) == (event.id))
        #expect((scheduler.rescheduleCount) == 1)
        #expect(!(model.reminderDenied))

        var edited = event
        edited.title = "League Cup"
        let editedSaved = await model.save(edited)
        #expect(editedSaved)
        #expect((model.events.count) == 1)
        #expect((model.events.first?.title) == "League Cup")

        await model.delete(edited)
        #expect(model.events.isEmpty)
        #expect((scheduler.rescheduleCount) == 3)
    }

    @Test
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

        #expect(saved)
        #expect(model.reminderDenied)
        #expect((model.events.first?.reminderLeadTime) == (EventReminderLeadTime.none))
    }

    @Test
    func testBlankTitleIsRejected() async {
        let model = PersonalCalendarViewModel(repository: InMemoryPersonalEventRepository())
        let saved = await model.save(PersonalEvent(title: "  ", startsAt: Date()))
        #expect(!saved)
        #expect(model.events.isEmpty)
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
