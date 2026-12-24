import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Personal league/tournament calendar: CRUD on local events with opt-in
/// local reminders. Entry point is Home; the next event also feeds the
/// widget snapshot.
struct PersonalCalendarView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: PersonalCalendarViewModel
    @State private var editorEvent: PersonalEvent?
    @State private var isCreatingEvent = false
    private let logger: AppLogger?

    init(
        repository: PersonalEventRepository,
        reminderScheduler: (any EventReminderScheduler)? = nil,
        deckRepository: DeckRepository? = nil,
        logger: AppLogger? = nil
    ) {
        self.logger = logger
        _viewModel = State(initialValue: PersonalCalendarViewModel(
            repository: repository,
            reminderScheduler: reminderScheduler,
            deckRepository: deckRepository,
            logger: logger
        ))
    }

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(appTheme.palette.warning)
                }
            }
            if viewModel.reminderDenied {
                Section {
                    Label(L10n.Calendar.reminderDenied, systemImage: "bell.slash")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            if viewModel.events.isEmpty, !viewModel.isLoading {
                Section {
                    PTLStateView(PTLStateContent(
                        kind: .empty,
                        title: L10n.Calendar.emptyTitle,
                        message: L10n.Calendar.emptyDescription,
                        systemImage: "calendar.badge.plus"
                    ))
                }
            }
            if !viewModel.upcomingEvents.isEmpty {
                Section(L10n.Calendar.upcoming) {
                    ForEach(viewModel.upcomingEvents) { event in
                        eventRow(event)
                    }
                }
            }
            if !viewModel.pastEvents.isEmpty {
                Section(L10n.Calendar.past) {
                    ForEach(viewModel.pastEvents) { event in
                        eventRow(event)
                    }
                }
            }
            Section {
                Text(L10n.Calendar.localOnlyFooter)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(appTheme.palette.background)
        .navigationTitle(L10n.Calendar.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isCreatingEvent = true
                } label: {
                    Label(L10n.Calendar.addEvent, systemImage: "plus")
                }
                .accessibilityIdentifier("calendar.addEvent")
            }
        }
        .task { await viewModel.load() }
        .sheet(isPresented: $isCreatingEvent) {
            PersonalEventEditorView(
                event: PersonalEvent(title: "", startsAt: Date().addingTimeInterval(24 * 60 * 60)),
                decks: viewModel.decks,
                isNew: true
            ) { event in
                await viewModel.save(event)
            }
        }
        .sheet(item: $editorEvent) { event in
            PersonalEventEditorView(event: event, decks: viewModel.decks, isNew: false) { edited in
                await viewModel.save(edited)
            }
        }
    }

    private func eventRow(_ event: PersonalEvent) -> some View {
        Button {
            editorEvent = event
        } label: {
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                HStack(spacing: PTLSpacing.sm) {
                    Text(event.title)
                        .font(.headline)
                        .foregroundStyle(appTheme.palette.textPrimary)
                    PTLBadge(L10n.Calendar.kindName(event.kind))
                    if event.reminderLeadTime != .none {
                        Image(systemName: "bell")
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.accentText)
                            .accessibilityLabel(L10n.Calendar.reminder)
                    }
                }
                Text(event.startsAt, format: .dateTime.day().month().year().hour().minute())
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                if let location = event.location, !location.isEmpty {
                    Text(location)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                if let deckName = viewModel.deckName(for: event) {
                    Text(deckName)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                if let notes = event.notes, !notes.isEmpty {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("calendar.event")
        .swipeActions(allowsFullSwipe: false) {
            Button(role: .destructive) {
                Task { await viewModel.delete(event) }
            } label: {
                Label(L10n.Calendar.delete, systemImage: "trash")
            }
            Button {
                Task {
                    await TournamentLiveActivityManager(logger: logger).start(
                        eventTitle: event.title,
                        deckName: viewModel.deckName(for: event),
                        startsAt: event.startsAt,
                        phase: L10n.Calendar.liveActivityInProgress
                    )
                }
            } label: {
                Label(L10n.Calendar.liveActivityStart, systemImage: "trophy")
            }
            .tint(appTheme.palette.accent)
        }
    }
}

private struct PersonalEventEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PersonalEvent
    let decks: [Deck]
    let isNew: Bool
    let onSave: (PersonalEvent) async -> Bool

    init(
        event: PersonalEvent,
        decks: [Deck],
        isNew: Bool,
        onSave: @escaping (PersonalEvent) async -> Bool
    ) {
        _draft = State(initialValue: event)
        self.decks = decks
        self.isNew = isNew
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.Calendar.eventTitle, text: $draft.title)
                        .accessibilityIdentifier("calendar.titleField")
                    Picker(L10n.Calendar.kind, selection: $draft.kind) {
                        ForEach(PersonalEventKind.allCases, id: \.self) { kind in
                            Text(L10n.Calendar.kindName(kind)).tag(kind)
                        }
                    }
                    DatePicker(L10n.Calendar.startsAt, selection: $draft.startsAt)
                    TextField(
                        L10n.Calendar.location,
                        text: Binding(
                            get: { draft.location ?? "" },
                            set: { draft.location = $0.isEmpty ? nil : $0 }
                        )
                    )
                    TextField(
                        L10n.Calendar.notes,
                        text: Binding(
                            get: { draft.notes ?? "" },
                            set: { draft.notes = $0.isEmpty ? nil : $0 }
                        ),
                        axis: .vertical
                    )
                }
                if !decks.isEmpty {
                    Section(L10n.Calendar.deck) {
                        Picker(L10n.Calendar.deck, selection: $draft.deckID) {
                            Text(L10n.Calendar.noDeck).tag(Deck.ID?.none)
                            ForEach(decks) { deck in
                                Text(deck.name).tag(Optional(deck.id))
                            }
                        }
                    }
                }
                Section {
                    Picker(L10n.Calendar.reminder, selection: $draft.reminderLeadTime) {
                        ForEach(EventReminderLeadTime.allCases, id: \.self) { leadTime in
                            Text(L10n.Calendar.reminderName(leadTime)).tag(leadTime)
                        }
                    }
                    .accessibilityIdentifier("calendar.reminderPicker")
                } footer: {
                    Text(L10n.Calendar.reminderFooter)
                }
            }
            .navigationTitle(isNew ? L10n.Calendar.addEvent : L10n.Calendar.editEvent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Decks.Create.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Decks.Notes.save) {
                        Task {
                            if await onSave(draft) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("calendar.saveEvent")
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        PersonalCalendarView(repository: PreviewPersonalEventRepository())
    }
}

private struct PreviewPersonalEventRepository: PersonalEventRepository {
    func events() async throws -> [PersonalEvent] {
        [PersonalEvent(
            title: "League night",
            startsAt: Date().addingTimeInterval(3 * 24 * 60 * 60),
            reminderLeadTime: .oneDay
        )]
    }

    func save(_ event: PersonalEvent) async throws {}
    func delete(id: PersonalEvent.ID) async throws {}
}
#endif
