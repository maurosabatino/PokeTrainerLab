import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

// MARK: - Start a day

struct LeagueDayStartView: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: LeagueDayViewModel

    @State private var title = ""
    @State private var eventID: UUID?
    @State private var deckID: UUID?
    @State private var variantID: UUID?
    @State private var format: DeckFormat = .standard

    private var selectedDeck: Deck? {
        viewModel.decks.first { $0.id == deckID } ?? viewModel.decks.first
    }

    private var selectedEvent: PersonalEvent? {
        viewModel.startableEvents.first { $0.id == eventID }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.LeagueDay.eventTitle, text: $title)
                        .accessibilityIdentifier("leagueDay.start.title")
                    if !viewModel.startableEvents.isEmpty {
                        Picker(L10n.LeagueDay.fromCalendar, selection: $eventID) {
                            Text(L10n.LeagueDay.noEvent).tag(UUID?.none)
                            ForEach(viewModel.startableEvents) { event in
                                Text(event.title).tag(Optional(event.id))
                            }
                        }
                        .onChange(of: eventID) { _, _ in
                            if let selectedEvent {
                                if title.trimmingCharacters(in: .whitespaces).isEmpty {
                                    title = selectedEvent.title
                                }
                                if let eventDeckID = selectedEvent.deckID {
                                    deckID = eventDeckID
                                    variantID = nil
                                }
                            }
                        }
                    }
                }
                Section {
                    Picker(L10n.LeagueDay.deck, selection: $deckID) {
                        ForEach(viewModel.decks) { deck in
                            Text(deck.name).tag(Optional(deck.id))
                        }
                    }
                    .onChange(of: deckID) { _, _ in variantID = nil }
                    if let selectedDeck {
                        let deckVariants = viewModel.variants(for: selectedDeck.id)
                        if !deckVariants.isEmpty {
                            Picker(L10n.LeagueDay.variant, selection: $variantID) {
                                Text(L10n.LeagueDay.variantCurrent).tag(UUID?.none)
                                ForEach(deckVariants) { variant in
                                    Text(variant.name).tag(Optional(variant.id))
                                }
                            }
                        }
                    }
                    Picker(L10n.LeagueDay.format, selection: $format) {
                        ForEach(DeckFormat.allCases, id: \.self) { format in
                            Text(verbatim: format.displayName).tag(format)
                        }
                    }
                } footer: {
                    Text(L10n.LeagueDay.variantLockHint)
                }
            }
            .navigationTitle(L10n.LeagueDay.startDay)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.LeagueDay.startDay) {
                        Task { await start() }
                    }
                    .disabled(
                        title.trimmingCharacters(in: .whitespaces).isEmpty
                            || selectedDeck == nil
                    )
                    .accessibilityIdentifier("leagueDay.start.confirm")
                }
            }
            .task {
                if deckID == nil {
                    deckID = viewModel.decks.first?.id
                }
            }
        }
    }

    private func start() async {
        guard let selectedDeck else { return }
        let variant = viewModel.variants(for: selectedDeck.id)
            .first { $0.id == variantID }
        let session = await viewModel.startSession(
            title: title,
            deck: selectedDeck,
            variant: variant,
            event: selectedEvent,
            format: format
        )
        if session != nil {
            dismiss()
        }
    }
}

// MARK: - Championship Points editor

struct ChampionshipPointsEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: LeagueDayViewModel
    let entry: ChampionshipPointsEntry?

    @State private var season: String
    @State private var date: Date
    @State private var eventType: ChampionshipEventType
    @State private var eventName: String
    @State private var placementText: String
    @State private var pointsText: String
    @State private var notes: String

    init(viewModel: LeagueDayViewModel, entry: ChampionshipPointsEntry?) {
        self.viewModel = viewModel
        self.entry = entry
        _season = State(initialValue: entry?.season ?? viewModel.lastSeason)
        _date = State(initialValue: entry?.date ?? Date())
        _eventType = State(initialValue: entry?.eventType ?? .leagueCup)
        _eventName = State(initialValue: entry?.eventName ?? "")
        _placementText = State(initialValue: entry?.placement.map(String.init) ?? "")
        _pointsText = State(initialValue: entry.map { String($0.points) } ?? "")
        _notes = State(initialValue: entry?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.LeagueDay.seasonPlaceholder, text: $season)
                    DatePicker(L10n.LeagueDay.eventDate, selection: $date, displayedComponents: .date)
                    Picker(L10n.LeagueDay.eventType, selection: $eventType) {
                        ForEach(ChampionshipEventType.allCases, id: \.self) { type in
                            Text(L10n.LeagueDay.championshipEventType(type)).tag(type)
                        }
                    }
                    TextField(L10n.LeagueDay.eventName, text: $eventName)
                    TextField(L10n.LeagueDay.placement, text: $placementText)
                        .keyboardType(.numberPad)
                    TextField(L10n.LeagueDay.pointsLabel, text: $pointsText)
                        .keyboardType(.numberPad)
                    TextField(L10n.LeagueDay.notes, text: $notes, axis: .vertical)
                }
            }
            .navigationTitle(L10n.LeagueDay.championshipPoints)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.LeagueDay.save) {
                        Task { await save() }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private var canSave: Bool {
        !season.trimmingCharacters(in: .whitespaces).isEmpty
            && !eventName.trimmingCharacters(in: .whitespaces).isEmpty
            && Int(pointsText) != nil
    }

    private func save() async {
        let saved = await viewModel.saveChampionshipPoints(ChampionshipPointsEntry(
            id: entry?.id ?? UUID(),
            season: season,
            date: date,
            eventType: eventType,
            eventName: eventName,
            placement: Int(placementText),
            points: Int(pointsText) ?? 0,
            leagueDaySessionID: entry?.leagueDaySessionID,
            notes: notes.isEmpty ? nil : notes
        ))
        if saved {
            dismiss()
        }
    }
}

// MARK: - Loan editor

struct CardLoanEditorView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss
    let viewModel: LeagueDayViewModel
    let loan: CardLoan?

    @State private var direction: CardLoanDirection
    @State private var searchText = ""
    @State private var results: [CardSummary] = []
    @State private var selectedCard: CardSummary?
    @State private var quantity: Int
    @State private var returnedQuantity: Int
    @State private var counterparty: String
    @State private var purpose: String
    @State private var lentAt: Date
    @State private var hasExpectedReturn: Bool
    @State private var expectedReturnAt: Date
    @State private var notes: String

    init(viewModel: LeagueDayViewModel, loan: CardLoan?) {
        self.viewModel = viewModel
        self.loan = loan
        _direction = State(initialValue: loan?.direction ?? .lentOut)
        _quantity = State(initialValue: loan?.quantity ?? 1)
        _returnedQuantity = State(initialValue: loan?.returnedQuantity ?? 0)
        _counterparty = State(initialValue: loan?.counterparty ?? "")
        _purpose = State(initialValue: loan?.purpose ?? "")
        _lentAt = State(initialValue: loan?.lentAt ?? Date())
        _hasExpectedReturn = State(initialValue: loan?.expectedReturnAt != nil)
        _expectedReturnAt = State(
            initialValue: loan?.expectedReturnAt ?? Date().addingTimeInterval(7 * 24 * 60 * 60)
        )
        _notes = State(initialValue: loan?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(L10n.LeagueDay.direction, selection: $direction) {
                        ForEach(CardLoanDirection.allCases, id: \.self) { direction in
                            Text(L10n.LeagueDay.loanDirection(direction)).tag(direction)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                cardSection
                Section {
                    Stepper(value: $quantity, in: 1...60) {
                        HStack {
                            Text(L10n.LeagueDay.quantity)
                            Spacer()
                            Text(quantity, format: .number).monospacedDigit()
                        }
                    }
                    if loan != nil {
                        Stepper(value: $returnedQuantity, in: 0...quantity) {
                            HStack {
                                Text(L10n.LeagueDay.returnedCopies)
                                Spacer()
                                Text(returnedQuantity, format: .number).monospacedDigit()
                            }
                        }
                    }
                    TextField(
                        direction == .lentOut
                            ? L10n.LeagueDay.counterpartyOut
                            : L10n.LeagueDay.counterpartyIn,
                        text: $counterparty
                    )
                    TextField(L10n.LeagueDay.purpose, text: $purpose)
                    DatePicker(L10n.LeagueDay.lentAt, selection: $lentAt, displayedComponents: .date)
                    Toggle(L10n.LeagueDay.hasExpectedReturn, isOn: $hasExpectedReturn)
                    if hasExpectedReturn {
                        DatePicker(
                            L10n.LeagueDay.expectedReturn,
                            selection: $expectedReturnAt,
                            displayedComponents: .date
                        )
                    }
                    TextField(L10n.LeagueDay.notes, text: $notes, axis: .vertical)
                }
            }
            .navigationTitle(L10n.LeagueDay.loans)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.LeagueDay.save) {
                        Task { await save() }
                    }
                    .disabled(!canSave)
                }
            }
            .task {
                if loan == nil { await viewModel.loadCardSummaries() }
            }
            .task(id: "\(viewModel.cardSearchIndexCount):\(searchText)") {
                let query = searchText
                results = []
                guard query.normalizedForSearch.count >= 2 else { return }
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                let matches = await viewModel.searchCards(query: query)
                guard !Task.isCancelled, query == searchText else { return }
                results = matches
            }
        }
    }

    @ViewBuilder
    private var cardSection: some View {
        Section(L10n.LeagueDay.card) {
            if let loan {
                Text(loan.cardName).font(.headline)
            } else if let selectedCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selectedCard.name).font(.headline)
                        Text(verbatim: cardDetail(selectedCard))
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    Spacer()
                    Button(L10n.LeagueDay.edit) { self.selectedCard = nil }
                }
            } else {
                TextField(L10n.LeagueDay.searchCard, text: $searchText)
                    .autocorrectionDisabled()
                ForEach(results) { card in
                    Button {
                        selectedCard = card
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.name)
                                .foregroundStyle(appTheme.palette.textPrimary)
                            Text(verbatim: cardDetail(card))
                                .font(.caption)
                                .foregroundStyle(appTheme.palette.textSecondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func cardDetail(_ card: CardSummary) -> String {
        let set = card.setAbbreviation.isEmpty ? card.setCode : card.setAbbreviation
        return "\(set) \(card.collectorNumber.numerator)"
    }

    private var canSave: Bool {
        (loan != nil || selectedCard != nil)
            && !counterparty.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func save() async {
        let variantID = loan?.variantID ?? selectedCard?.id ?? ""
        let deckLimitID = loan?.deckLimitID ?? selectedCard?.identity.deckLimitID ?? ""
        let cardName = loan?.cardName ?? selectedCard?.name ?? ""
        var draft = CardLoan(
            id: loan?.id ?? UUID(),
            direction: direction,
            variantID: variantID,
            deckLimitID: deckLimitID,
            cardName: cardName,
            quantity: quantity,
            returnedQuantity: min(returnedQuantity, quantity),
            counterparty: counterparty,
            purpose: purpose.isEmpty ? nil : purpose,
            deckID: loan?.deckID,
            lentAt: lentAt,
            expectedReturnAt: hasExpectedReturn ? expectedReturnAt : nil,
            returnedAt: loan?.returnedAt,
            notes: notes.isEmpty ? nil : notes
        )
        if draft.isFullyReturned {
            draft = draft.settingReturnedQuantity(draft.quantity, now: Date())
        }
        if await viewModel.saveLoan(draft) {
            dismiss()
        }
    }
}
