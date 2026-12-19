import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// v1.1 deep-collection hub: physical locations, pull/return lists,
/// append-only ledger with reconciliation, dated price history with
/// declared coverage, and sweep-scan session resume. Native List/
/// Form/toolbar throughout (Liquid Glass); no custom chrome.
struct DeepCollectionView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: DeepCollectionViewModel
    @State private var isAddingLocation = false
    @State private var isAddingLedger = false
    @State private var isScannerPresented = false
    @State private var showsReturnList = false

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let language: CardLanguage
    private let logger: AppLogger?

    init(
        deepRepository: (any DeepCollectionRepository)?,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository?,
        deckRepository: DeckRepository?,
        cardPricingRepository: CardPricingRepository? = nil,
        language: CardLanguage = .appDefault,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.language = language
        self.logger = logger
        _viewModel = State(initialValue: DeepCollectionViewModel(
            deepRepository: deepRepository,
            cardRepository: cardRepository,
            cardOwnershipRepository: cardOwnershipRepository,
            deckRepository: deckRepository,
            cardPricingRepository: cardPricingRepository,
            language: language,
            logger: logger
        ))
    }

    var body: some View {
        Group {
            if viewModel.isAvailable {
                content
            } else {
                PTLStateView(PTLStateContent(
                    kind: .empty, title: L10n.Deep.title,
                    message: L10n.Deep.unavailable, systemImage: "tray.full"
                ))
            }
        }
        .background(appTheme.palette.background)
        .navigationTitle(L10n.Deep.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isScannerPresented = true
                } label: {
                    Image(systemName: "camera.viewfinder")
                }
                .accessibilityLabel(L10n.Deep.Sweep.entry)
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                AppOverflowMenu {
                    Button {
                        isAddingLocation = true
                    } label: {
                        Label(L10n.Deep.Locations.add, systemImage: "tray.full")
                    }
                    Button {
                        isAddingLedger = true
                    } label: {
                        Label(L10n.Deep.Ledger.add, systemImage: "list.bullet.rectangle")
                    }
                    Button {
                        Task { await viewModel.captureStoredPrices() }
                    } label: {
                        Label(L10n.Deep.Prices.capture, systemImage: "chart.line.uptrend.xyaxis")
                    }
                }
            }
        }
        .sheet(isPresented: $isAddingLocation) {
            AddStorageLocationSheet { name, kind, note in
                Task { await viewModel.addLocation(name: name, kind: kind, note: note) }
            }
        }
        .sheet(isPresented: $isAddingLedger) {
            AddLedgerEntrySheet(viewModel: viewModel)
        }
        .sheet(isPresented: $isScannerPresented) {
            CardScannerView(
                cardRepository: cardRepository,
                cardOwnershipRepository: cardOwnershipRepository,
                deckRepository: deckRepository,
                preferredLanguage: language,
                logger: logger,
                startsInSweepMode: true
            )
            .onDisappear { Task { await viewModel.load() } }
        }
        .task { await viewModel.load() }
    }

    private var content: some View {
        List {
            Section {
                Text(L10n.Deep.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(PTLColors.secondaryText)
                if let errorMessage = viewModel.errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.warning)
                }
                if let statusMessage = viewModel.statusMessage {
                    Text(statusMessage)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(appTheme.palette.successText)
                }
            }

            locationsSection
            pullSection
            ledgerSection
            pricesSection
            sweepSection

            Section {
                Text(L10n.Deep.limitsNote)
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
            }
        }
        .refreshable { await viewModel.load() }
    }

    // MARK: Locations

    private var locationsSection: some View {
        Section(L10n.Deep.Locations.title) {
            if viewModel.activeLocations.isEmpty {
                Text(L10n.Deep.Locations.empty)
                    .font(.subheadline)
                    .foregroundStyle(PTLColors.secondaryText)
            }
            ForEach(viewModel.activeLocations) { location in
                HStack(spacing: PTLSpacing.sm) {
                    Image(systemName: icon(for: location.kind))
                        .foregroundStyle(appTheme.palette.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: location.name)
                            .font(.subheadline.weight(.semibold))
                        Text(verbatim: locationSubtitle(location))
                            .font(.caption)
                            .foregroundStyle(PTLColors.secondaryText)
                    }
                    Spacer()
                    Text(L10n.Deep.Locations.copies(viewModel.copiesInLocation(location.id)))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(PTLColors.secondaryText)
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        Task { await viewModel.archiveLocation(location) }
                    } label: {
                        Label(L10n.Deep.Locations.archive, systemImage: "archivebox")
                    }
                }
            }
            Button {
                isAddingLocation = true
            } label: {
                Label(L10n.Deep.Locations.add, systemImage: "plus.circle")
            }
        }
    }

    private func icon(for kind: StorageLocationKind) -> String {
        switch kind {
        case .binder: "book.closed"
        case .box: "archivebox"
        case .deckBox: "rectangle.stack"
        case .other: "tray"
        }
    }

    private func locationSubtitle(_ location: StorageLocation) -> String {
        let kind = L10n.Deep.Locations.kindLabel(location.kind)
        return location.note.isEmpty ? kind : "\(kind) · \(location.note)"
    }

    // MARK: Pull / return

    private var pullSection: some View {
        Section(L10n.Deep.Pull.title) {
            if viewModel.decks.isEmpty {
                Text(L10n.Deep.Pull.noDecks)
                    .font(.subheadline)
                    .foregroundStyle(PTLColors.secondaryText)
            } else {
                Picker(L10n.Deep.Pull.chooseDeck, selection: Bindable(viewModel).selectedDeckID) {
                    ForEach(viewModel.decks) { deck in
                        Text(verbatim: deck.name).tag(Optional(deck.id))
                    }
                }
                Picker(L10n.Deep.Pull.title, selection: $showsReturnList) {
                    Text(L10n.Deep.Pull.pullList).tag(false)
                    Text(L10n.Deep.Pull.returnList).tag(true)
                }
                .pickerStyle(.segmented)
                if let plan = viewModel.pullPlan() {
                    Text(L10n.Deep.Pull.summary(
                        allocated: plan.totalAllocated, needed: plan.totalNeeded
                    ))
                    .font(.subheadline.weight(.semibold))
                    if plan.isComplete {
                        Label(L10n.Deep.Pull.complete, systemImage: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(appTheme.palette.successText)
                    }
                    ForEach(plan.groups) { group in
                        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                            Label(
                                group.locationName ?? L10n.Deep.Locations.unassigned,
                                systemImage: showsReturnList
                                    ? "arrow.uturn.backward.circle" : "hand.raised"
                            )
                            .font(.subheadline.weight(.semibold))
                            ForEach(group.lines) { line in
                                HStack {
                                    Text(verbatim: line.displayName)
                                        .font(.subheadline)
                                    if !line.positionLabel.isEmpty {
                                        Text(verbatim: line.positionLabel)
                                            .font(.caption)
                                            .foregroundStyle(PTLColors.secondaryText)
                                    }
                                    Spacer()
                                    Text(verbatim: "×\(line.quantity)")
                                        .font(.subheadline.monospacedDigit())
                                }
                            }
                        }
                        .padding(.vertical, PTLSpacing.xxs)
                    }
                    if !plan.missing.isEmpty {
                        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                            Label(L10n.Deep.Pull.missing, systemImage: "exclamationmark.circle")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(appTheme.palette.warning)
                            ForEach(plan.missing) { line in
                                HStack {
                                    Text(verbatim: line.displayName)
                                        .font(.subheadline)
                                    Spacer()
                                    Text(verbatim: "×\(line.quantity)")
                                        .font(.subheadline.monospacedDigit())
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Ledger

    private var ledgerSection: some View {
        Section(L10n.Deep.Ledger.title) {
            if !viewModel.unreconciled.isEmpty {
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    Label(L10n.Deep.Ledger.reconcile, systemImage: "scale.3d")
                        .font(.subheadline.weight(.semibold))
                    ForEach(viewModel.unreconciled.prefix(10)) { reconciliation in
                        HStack {
                            Text(verbatim: viewModel.cardName(
                                variantID: reconciliation.variantID
                            ))
                            .font(.subheadline)
                            Spacer()
                            Text(L10n.Deep.Ledger.discrepancy(
                                owned: reconciliation.ownedCopies,
                                ledger: reconciliation.ledgerNetCopies
                            ))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(PTLColors.secondaryText)
                        }
                    }
                    Button(L10n.Deep.Ledger.alignAll) {
                        Task { await viewModel.alignReconciliations() }
                    }
                    .font(.subheadline.weight(.semibold))
                }
            } else if !viewModel.ledger.isEmpty {
                Label(L10n.Deep.Ledger.reconciled, systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(appTheme.palette.successText)
            }
            if viewModel.ledger.isEmpty {
                Text(L10n.Deep.Ledger.empty)
                    .font(.subheadline)
                    .foregroundStyle(PTLColors.secondaryText)
            }
            ForEach(Array(viewModel.ledger.reversed().prefix(30))) { entry in
                ledgerRow(entry)
            }
            Button {
                isAddingLedger = true
            } label: {
                Label(L10n.Deep.Ledger.add, systemImage: "plus.circle")
            }
            Text(L10n.Deep.Ledger.appendOnlyNote)
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
        }
    }

    private func ledgerRow(_ entry: LedgerEntry) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: viewModel.cardName(variantID: entry.variantID))
                    .font(.subheadline.weight(.semibold))
                Text(verbatim: ledgerSubtitle(entry))
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
            }
            Spacer()
            Text(verbatim: entry.signedQuantity > 0
                ? "+\(entry.signedQuantity)" : "\(entry.signedQuantity)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(entry.signedQuantity >= 0
                    ? appTheme.palette.successText : appTheme.palette.danger)
        }
        .swipeActions(edge: .trailing) {
            Button {
                Task { await viewModel.reverseLedger(entry) }
            } label: {
                Label(L10n.Deep.Ledger.reverse, systemImage: "arrow.uturn.backward")
            }
        }
    }

    private func ledgerSubtitle(_ entry: LedgerEntry) -> String {
        var parts = [
            L10n.Deep.Ledger.kindLabel(entry.kind),
            entry.occurredAt.formatted(date: .abbreviated, time: .omitted)
        ]
        if let total = entry.totalPrice, let currency = entry.currencyCode {
            parts.append(total.formatted(.currency(code: currency)))
        }
        if !entry.counterparty.isEmpty { parts.append(entry.counterparty) }
        if entry.locationID != nil {
            parts.append(viewModel.locationName(entry.locationID))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Prices

    private var pricesSection: some View {
        Section(L10n.Deep.Prices.title) {
            let coverage = viewModel.coverage
            Text(L10n.Deep.Prices.coverage(
                priced: coverage.pricedCopies, total: coverage.totalCopies
            ))
            .font(.subheadline.weight(.semibold))
            ForEach(coverage.totalsByCurrency.sorted(by: { $0.key < $1.key }), id: \.key) {
                currency, total in
                LabeledContent {
                    Text(total, format: .currency(code: currency))
                        .monospacedDigit()
                } label: {
                    Text(verbatim: currency)
                }
            }
            if let newest = coverage.newestCapture {
                Text(verbatim: newest.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
            }
            if !coverage.sources.isEmpty {
                Text(verbatim: coverage.sources
                    .map { L10n.Deep.Prices.sourceLabel($0) }
                    .joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(PTLColors.secondaryText)
            }
            Button {
                Task { await viewModel.captureStoredPrices() }
            } label: {
                Label(L10n.Deep.Prices.capture, systemImage: "camera.metering.center.weighted")
            }
            Text(L10n.Deep.Prices.captureNote)
                .font(.caption)
                .foregroundStyle(PTLColors.secondaryText)
        }
    }

    // MARK: Sweep

    private var sweepSection: some View {
        Section(L10n.Deep.Sweep.title) {
            if let session = viewModel.activeSession {
                Text(L10n.Deep.Sweep.queueSummary(
                    confirmed: session.confirmedCopies, pending: session.pendingCount
                ))
                .font(.subheadline.weight(.semibold))
                Button {
                    isScannerPresented = true
                } label: {
                    Label(L10n.Deep.Sweep.resume, systemImage: "camera.viewfinder")
                }
                Button(role: .destructive) {
                    Task { await viewModel.discardActiveSession() }
                } label: {
                    Label(L10n.Deep.Sweep.discard, systemImage: "trash")
                }
            } else {
                Text(L10n.Deep.Sweep.hint)
                    .font(.subheadline)
                    .foregroundStyle(PTLColors.secondaryText)
                Button {
                    isScannerPresented = true
                } label: {
                    Label(L10n.Deep.Sweep.start, systemImage: "camera.viewfinder")
                }
            }
        }
    }
}

// MARK: - Sheets

private struct AddStorageLocationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind: StorageLocationKind = .binder
    @State private var note = ""
    let onSave: (String, StorageLocationKind, String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField(L10n.Deep.Locations.name, text: $name)
                Picker(L10n.Deep.Locations.kind, selection: $kind) {
                    ForEach(StorageLocationKind.allCases, id: \.self) { kind in
                        Text(L10n.Deep.Locations.kindLabel(kind)).tag(kind)
                    }
                }
                TextField(L10n.Deep.Locations.note, text: $note)
            }
            .navigationTitle(L10n.Deep.Locations.add)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) {
                        onSave(name, kind, note)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

private struct AddLedgerEntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: DeepCollectionViewModel
    @State private var searchText = ""
    @State private var searchResults: [CardSummary] = []
    @State private var selectedVariantID: String?
    @State private var kind: LedgerEntryKind = .purchase
    @State private var quantity = 1
    @State private var unitPriceText = ""
    @State private var counterparty = ""
    @State private var source = ""
    @State private var locationID: UUID?
    @State private var positionLabel = ""
    @State private var occurredAt = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section(L10n.Deep.Ledger.card) {
                    TextField(L10n.Collection.searchPrompt, text: $searchText)
                        .autocorrectionDisabled()
                        .onSubmit { Task { await search() } }
                    ForEach(searchResults, id: \.identity.variantID) { summary in
                        cardRow(summary)
                    }
                    ForEach(viewModel.ownedSummaries.prefix(10), id: \.identity.variantID) {
                        summary in
                        cardRow(summary)
                    }
                }
                Section {
                    Picker(L10n.Deep.Ledger.kind, selection: $kind) {
                        ForEach(LedgerEntryKind.allCases, id: \.self) { kind in
                            Text(L10n.Deep.Ledger.kindLabel(kind)).tag(kind)
                        }
                    }
                    Stepper(value: $quantity, in: kind == .correction ? -99...99 : 1...999) {
                        LabeledContent(L10n.Deep.Ledger.quantity) {
                            Text(quantity, format: .number).monospacedDigit()
                        }
                    }
                    TextField(L10n.Deep.Ledger.unitPrice, text: $unitPriceText)
                        .keyboardType(.decimalPad)
                    TextField(L10n.Deep.Ledger.counterparty, text: $counterparty)
                    TextField(L10n.Deep.Ledger.source, text: $source)
                    Picker(L10n.Deep.Locations.title, selection: $locationID) {
                        Text(L10n.Deep.Locations.unassigned).tag(UUID?.none)
                        ForEach(viewModel.activeLocations) { location in
                            Text(verbatim: location.name).tag(Optional(location.id))
                        }
                    }
                    TextField(L10n.Deep.Locations.position, text: $positionLabel)
                    DatePicker(
                        L10n.Deep.Ledger.date, selection: $occurredAt,
                        displayedComponents: .date
                    )
                }
            }
            .navigationTitle(L10n.Deep.Ledger.add)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) {
                        save()
                        dismiss()
                    }
                    .disabled(selectedVariantID == nil || quantity == 0)
                }
            }
        }
    }

    private func cardRow(_ summary: CardSummary) -> some View {
        Button {
            selectedVariantID = summary.identity.variantID
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: summary.name)
                    Text(verbatim: "\(summary.setAbbreviation) · \(summary.collectorNumber.full)")
                        .font(.caption)
                        .foregroundStyle(PTLColors.secondaryText)
                }
                Spacer()
                if selectedVariantID == summary.identity.variantID {
                    Image(systemName: "checkmark.circle.fill")
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func search() async {
        searchResults = await viewModel.searchCards(query: searchText)
    }

    private func save() {
        guard let selectedVariantID else { return }
        let price = Double(unitPriceText.replacingOccurrences(of: ",", with: "."))
        let entry = LedgerEntry(
            variantID: selectedVariantID, kind: kind, quantity: quantity,
            unitPrice: price, currencyCode: price == nil ? nil : "EUR",
            counterparty: counterparty, source: source,
            locationID: locationID, positionLabel: positionLabel,
            occurredAt: occurredAt
        )
        Task { await viewModel.recordLedger(entry) }
    }
}
