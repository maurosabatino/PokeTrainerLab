import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class PersonalCalendarViewModel {
    private(set) var events: [PersonalEvent] = []
    private(set) var decks: [Deck] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// Set when a reminder was requested but notifications are denied:
    /// the event is still saved, without a reminder.
    private(set) var reminderDenied = false

    private let repository: PersonalEventRepository
    private let reminderScheduler: (any EventReminderScheduler)?
    private let deckRepository: DeckRepository?
    private let logger: AppLogger?
    private let now: Date

    init(
        repository: PersonalEventRepository,
        reminderScheduler: (any EventReminderScheduler)? = nil,
        deckRepository: DeckRepository? = nil,
        logger: AppLogger? = nil,
        now: Date = Date()
    ) {
        self.repository = repository
        self.reminderScheduler = reminderScheduler
        self.deckRepository = deckRepository
        self.logger = logger
        self.now = now
    }

    var upcomingEvents: [PersonalEvent] {
        events.filter { $0.startsAt > now }
    }

    var pastEvents: [PersonalEvent] {
        events.filter { $0.startsAt <= now }.sorted { $0.startsAt > $1.startsAt }
    }

    var nextEvent: PersonalEvent? {
        PlanEventRemindersUseCase().nextEvent(events: events, now: now)
    }

    func deckName(for event: PersonalEvent) -> String? {
        guard let deckID = event.deckID else { return nil }
        return decks.first { $0.id == deckID }?.name
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        do {
            events = try await repository.events()
            if let deckRepository {
                decks = try await deckRepository.decks()
            }
            await reminderScheduler?.reschedule(events: events, now: Date())
        } catch {
            logger?.error("Failed loading personal calendar: \(error)")
            errorMessage = L10n.Calendar.loadError
        }
        isLoading = false
    }

    /// Saves an event. A reminder lead time asks for notification
    /// authorization first; if denied, the event saves with no reminder
    /// and `reminderDenied` tells the UI to say so.
    func save(_ event: PersonalEvent) async -> Bool {
        var event = event
        event.title = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !event.title.isEmpty else { return false }
        event.updatedAt = Date()
        reminderDenied = false
        if event.reminderLeadTime != .none, let reminderScheduler {
            let granted = await reminderScheduler.requestAuthorization()
            if !granted {
                event.reminderLeadTime = .none
                reminderDenied = true
            }
        }
        do {
            try await repository.save(event)
            events = try await repository.events()
            await reminderScheduler?.reschedule(events: events, now: Date())
            return true
        } catch {
            logger?.error("Failed saving personal event: \(error)")
            errorMessage = L10n.Calendar.saveError
            return false
        }
    }

    func delete(_ event: PersonalEvent) async {
        do {
            try await repository.delete(id: event.id)
            events = try await repository.events()
            await reminderScheduler?.reschedule(events: events, now: Date())
        } catch {
            logger?.error("Failed deleting personal event: \(error)")
            errorMessage = L10n.Calendar.saveError
        }
    }
}
