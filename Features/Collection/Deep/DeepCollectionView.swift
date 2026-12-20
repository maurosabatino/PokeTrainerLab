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
    @State private var locationKindFilter: StorageLocationKind?
    @State private var locationQuery = ""
    @State private var showsArchivedLocations = false
    @State private var editingLocation: StorageLocation?
    @State private var priceRange: DeepCollectionUseCase.PriceHistoryRange = .days90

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
            StorageLocationEditorSheet(
                location: nil, coverCandidates: viewModel.ownedSummaries
            ) { draft in
                Task {
                    await viewModel.addLocation(
                        name: draft.name, kind: draft.kind, note: draft.note,
                        physicalPlace: draft.physicalPlace,
                        coverVariantID: draft.coverVariantID,
                        targetCopies: draft.targetCopies,
                        pocketsPerPage: draft.pocketsPerPage
                    )
                }
            }
        }
        .sheet(item: $editingLocation) { location in
            StorageLocationEditorSheet(
                location: location, coverCandidates: viewModel.ownedSummaries
            ) { draft in
                Task { await viewModel.updateLocation(draft) }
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
                    .foregroundStyle(appTheme.palette.textSecondary)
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
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
        .refreshable { await viewModel.load() }
    }

    // MARK: Locations

    private var locationsSection: some View {
        Section(L10n.Deep.Locations.title) {
            Picker(L10n.Deep.Locations.kind, selection: $locationKindFilter) {
                Text(L10n.Deep.Locations.filterAll).tag(StorageLocationKind?.none)
                ForEach(StorageLocationKind.allCases, id: \.self) { kind in
                    Text(L10n.Deep.Locations.kindLabel(kind)).tag(Optional(kind))
                }
            }
            .pickerStyle(.segmented)
            TextField(L10n.Deep.Locations.search, text: $locationQuery)
                .autocorrectionDisabled()
            Toggle(L10n.Deep.Locations.showArchived, isOn: $showsArchivedLocations)
                .font(.subheadline)
            let visible = viewModel.filteredLocations(
                kind: locationKindFilter, query: locationQuery,
                includeArchived: showsArchivedLocations
            )
            if visible.isEmpty {
                Text(viewModel.locations.isEmpty
                    ? L10n.Deep.Locations.empty : L10n.Deep.Locations.noResults)
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
            } else {
                LazyVGrid(
                    columns: [GridItem(.flexible()), GridItem(.flexible())],
                    spacing: PTLSpacing.md
                ) {
                    ForEach(visible) { location in
                        NavigationLink {
                            StorageLocationDetailView(
                                viewModel: viewModel, locationID: location.id
                            )
                        } label: {
                            locationCell(location)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                editingLocation = location
                            } label: {
                                Label(L10n.Deep.Locations.edit, systemImage: "pencil")
                            }
                            if location.isArchived {
                                Button {
                                    Task {
                                        await viewModel.unarchiveLocation(location)
                                    }
                                } label: {
                                    Label(
                                        L10n.Deep.Locations.unarchive,
                                        systemImage: "arrow.uturn.backward"
                                    )
                                }
                            } else {
                                Button(role: .destructive) {
                                    Task {
                                        await viewModel.archiveLocation(location)
                                    }
                                } label: {
                                    Label(
                                        L10n.Deep.Locations.archive,
                                        systemImage: "archivebox"
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, PTLSpacing.xs)
            }
            Button {
                isAddingLocation = true
            } label: {
                Label(L10n.Deep.Locations.add, systemImage: "plus.circle")
            }
        }
    }

    private func locationCell(_ location: StorageLocation) -> some View {
        let summary = viewModel.summary(for: location)
        return VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            ZStack(alignment: .topTrailing) {
                if let cover = viewModel.coverSummary(for: location),
                   let url = cover.images.front {
                    CachedAsyncImage(url: url, bucket: .thumbnail) { phase in
                        switch phase {
                        case let .success(image):
                            image.resizable().scaledToFill()
                        default:
                            locationPlaceholder(location)
                        }
                    }
                    .frame(height: 96)
                    .frame(maxWidth: .infinity)
                    .clipped()
                } else {
                    locationPlaceholder(location)
                        .frame(height: 96)
                        .frame(maxWidth: .infinity)
                }
                if let fraction = summary?.targetFraction {
                    miniRing(fraction: fraction)
                        .padding(PTLSpacing.xs)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: PTLCornerRadius.md))
            Text(verbatim: location.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text(verbatim: locationSubtitle(location))
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
                .lineLimit(1)
            Text(L10n.Deep.Locations.copies(summary?.copies ?? 0))
                .font(.caption.monospacedDigit())
                .foregroundStyle(appTheme.palette.textSecondary)
            if let target = location.targetCopies {
                Text(L10n.Deep.Locations.targetProgress(
                    copies: summary?.copies ?? 0, target: target
                ))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(appTheme.palette.textSecondary)
            }
            if location.isArchived {
                Label(L10n.Deep.Locations.archived, systemImage: "archivebox")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(appTheme.palette.warning)
            }
        }
        .padding(PTLSpacing.sm)
        .background(
            appTheme.palette.surface,
            in: RoundedRectangle(cornerRadius: PTLCornerRadius.md)
        )
        .opacity(location.isArchived ? 0.6 : 1)
    }

    private func locationPlaceholder(_ location: StorageLocation) -> some View {
        ZStack {
            appTheme.palette.surfaceMuted
            Image(systemName: icon(for: location.kind))
                .font(.title)
                .foregroundStyle(appTheme.palette.accent)
        }
    }

    private func miniRing(fraction: Double) -> some View {
        ZStack {
            Circle()
                .stroke(appTheme.palette.surfaceMuted, lineWidth: 4)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(fraction, 0), 1)))
                .stroke(
                    appTheme.palette.accent,
                    style: StrokeStyle(lineWidth: 4, lineCap: .round)
                )
                .rotationEffect(Angle(degrees: -90))
            Text(fraction, format: .percent.precision(.fractionLength(1)))
                .font(.caption2.weight(.bold).monospacedDigit())
        }
        .frame(width: 40, height: 40)
        .padding(2)
        .background(appTheme.palette.surface, in: Circle())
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
        var parts = [L10n.Deep.Locations.kindLabel(location.kind)]
        if !location.physicalPlace.isEmpty { parts.append(location.physicalPlace) }
        if !location.note.isEmpty { parts.append(location.note) }
        return parts.joined(separator: " · ")
    }

    // MARK: Pull / return

    private var pullSection: some View {
        Section(L10n.Deep.Pull.title) {
            if viewModel.decks.isEmpty {
                Text(L10n.Deep.Pull.noDecks)
                    .font(.subheadline)
                    .foregroundStyle(appTheme.palette.textSecondary)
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
                                            .foregroundStyle(appTheme.palette.textSecondary)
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
                            .foregroundStyle(appTheme.palette.textSecondary)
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
                    .foregroundStyle(appTheme.palette.textSecondary)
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
                .foregroundStyle(appTheme.palette.textSecondary)
        }
    }

    private func ledgerRow(_ entry: LedgerEntry) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: viewModel.cardName(variantID: entry.variantID))
                    .font(.subheadline.weight(.semibold))
                Text(verbatim: ledgerSubtitle(entry))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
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
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            if !coverage.sources.isEmpty {
                Text(verbatim: coverage.sources
                    .map { L10n.Deep.Prices.sourceLabel($0) }
                    .joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            Picker(L10n.Deep.Prices.range, selection: $priceRange) {
                ForEach(
                    DeepCollectionUseCase.PriceHistoryRange.allCases, id: \.self
                ) { range in
                    Text(L10n.Deep.Prices.rangeLabel(range)).tag(range)
                }
            }
            .pickerStyle(.segmented)
            ForEach(viewModel.priceSeries(range: priceRange).prefix(8)) { series in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: viewModel.cardName(variantID: series.variantID))
                        .font(.subheadline.weight(.semibold))
                    Text(verbatim: L10n.Deep.Prices.sourceLabel(series.source)
                        + " · " + series.currencyCode)
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                    if let minimum = series.minimum, let maximum = series.maximum {
                        Text(L10n.Deep.Prices.stats(
                            min: minimum.formatted(
                                .currency(code: series.currencyCode)
                            ),
                            max: maximum.formatted(
                                .currency(code: series.currencyCode)
                            ),
                            change: (series.change ?? 0).formatted(
                                .currency(code: series.currencyCode)
                            )
                        ))
                        .font(.caption.monospacedDigit())
                    }
                    Text(L10n.Deep.Prices.seriesPoints(series.points.count))
                        .font(.caption2)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            }
            ForEach(viewModel.costVsValue) { row in
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.Deep.Prices.costVsValue)
                        .font(.subheadline.weight(.semibold))
                    LabeledContent(L10n.Deep.Prices.netCost) {
                        Text(row.netCost, format: .currency(code: row.currencyCode))
                            .monospacedDigit()
                    }
                    LabeledContent(L10n.Deep.Prices.currentValue) {
                        Text(
                            row.currentValue,
                            format: .currency(code: row.currencyCode)
                        )
                        .monospacedDigit()
                    }
                    LabeledContent(L10n.Deep.Prices.delta) {
                        Text(row.delta, format: .currency(code: row.currencyCode))
                            .monospacedDigit()
                            .foregroundStyle(row.delta >= 0
                                ? appTheme.palette.successText
                                : appTheme.palette.danger)
                    }
                    if !row.isComplete {
                        Text(L10n.Deep.Prices.partial)
                            .font(.caption2)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
                .font(.subheadline)
            }
            Button {
                Task { await viewModel.captureStoredPrices() }
            } label: {
                Label(L10n.Deep.Prices.capture, systemImage: "camera.metering.center.weighted")
            }
            Text(L10n.Deep.Prices.captureNote)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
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
                    .foregroundStyle(appTheme.palette.textSecondary)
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

private struct StorageLocationDetailView: View {
    @Environment(\.appTheme) private var appTheme
    @Bindable var viewModel: DeepCollectionViewModel
    let locationID: UUID
    @State private var isEditing = false

    private var location: StorageLocation? {
        viewModel.locations.first { $0.id == locationID }
    }

    var body: some View {
        Group {
            if let location {
                List {
                    Section {
                        if let cover = viewModel.coverSummary(for: location),
                           let url = cover.images.front {
                            CachedAsyncImage(url: url, bucket: .detail) { phase in
                                switch phase {
                                case let .success(image):
                                    image.resizable().scaledToFit()
                                default:
                                    Image(systemName: "book.closed")
                                        .font(.largeTitle)
                                        .foregroundStyle(appTheme.palette.accent)
                                }
                            }
                            .frame(maxHeight: 220)
                        }
                        LabeledContent(L10n.Deep.Locations.kind) {
                            Text(L10n.Deep.Locations.kindLabel(location.kind))
                        }
                        if !location.physicalPlace.isEmpty {
                            LabeledContent(L10n.Deep.Locations.physicalPlace) {
                                Text(verbatim: location.physicalPlace)
                            }
                        }
                        if !location.note.isEmpty {
                            LabeledContent(L10n.Deep.Locations.note) {
                                Text(verbatim: location.note)
                            }
                        }
                        if let summary = viewModel.summary(for: location) {
                            LabeledContent(L10n.Deep.Locations.contents) {
                                Text(verbatim: L10n.Deep.Locations.copies(summary.copies)
                                    + " · "
                                    + L10n.Deep.Locations.distinct(
                                        summary.distinctPrintings
                                    ))
                                .monospacedDigit()
                            }
                            if let fraction = summary.targetFraction,
                               let target = location.targetCopies {
                                VStack(spacing: PTLSpacing.xs) {
                                    PTLProgressRing(
                                        progress: fraction,
                                        title: L10n.Deep.Locations.targetCopies,
                                        subtitle: L10n.Deep.Locations.targetProgress(
                                            copies: summary.copies, target: target
                                        )
                                    )
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        if location.isArchived {
                            Label(
                                L10n.Deep.Locations.archived,
                                systemImage: "archivebox"
                            )
                            .foregroundStyle(appTheme.palette.warning)
                        }
                    }
                    Section(L10n.Deep.Locations.contents) {
                        let contents = viewModel.placements(in: location.id)
                        if contents.isEmpty {
                            Text(L10n.Deep.Locations.empty)
                                .foregroundStyle(appTheme.palette.textSecondary)
                        }
                        ForEach(contents) { placement in
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: viewModel.cardName(
                                        variantID: placement.variantID
                                    ))
                                    .font(.subheadline)
                                    if !placement.positionLabel.isEmpty {
                                        Text(verbatim: placement.positionLabel)
                                            .font(.caption)
                                            .foregroundStyle(appTheme.palette.textSecondary)
                                    }
                                }
                                Spacer()
                                Text(verbatim: "×\(placement.quantity)")
                                    .font(.subheadline.monospacedDigit())
                            }
                        }
                    }
                    Section {
                        Button {
                            isEditing = true
                        } label: {
                            Label(L10n.Deep.Locations.edit, systemImage: "pencil")
                        }
                        if location.isArchived {
                            Button {
                                Task {
                                    await viewModel.unarchiveLocation(location)
                                }
                            } label: {
                                Label(
                                    L10n.Deep.Locations.unarchive,
                                    systemImage: "arrow.uturn.backward"
                                )
                            }
                        } else {
                            Button(role: .destructive) {
                                Task { await viewModel.archiveLocation(location) }
                            } label: {
                                Label(
                                    L10n.Deep.Locations.archive,
                                    systemImage: "archivebox"
                                )
                            }
                        }
                    }
                }
                .navigationTitle(location.name)
                .navigationBarTitleDisplayMode(.inline)
                .sheet(isPresented: $isEditing) {
                    StorageLocationEditorSheet(
                        location: location,
                        coverCandidates: viewModel.ownedSummaries
                    ) { draft in
                        Task { await viewModel.updateLocation(draft) }
                    }
                }
            } else {
                PTLStateView(PTLStateContent(
                    kind: .empty, title: L10n.Deep.Locations.title,
                    message: L10n.Deep.Locations.noResults,
                    systemImage: "tray"
                ))
            }
        }
    }
}

private struct StorageLocationEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: StorageLocation
    @State private var targetText: String
    @State private var pocketsText: String
    let coverCandidates: [CardSummary]
    let onSave: (StorageLocation) -> Void

    init(
        location: StorageLocation?,
        coverCandidates: [CardSummary],
        onSave: @escaping (StorageLocation) -> Void
    ) {
        let initial = location ?? StorageLocation(name: "")
        _draft = State(initialValue: initial)
        _targetText = State(
            initialValue: initial.targetCopies.map(String.init) ?? ""
        )
        _pocketsText = State(
            initialValue: initial.pocketsPerPage.map(String.init) ?? ""
        )
        self.coverCandidates = coverCandidates
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(L10n.Deep.Locations.name, text: $draft.name)
                Picker(L10n.Deep.Locations.kind, selection: $draft.kind) {
                    ForEach(StorageLocationKind.allCases, id: \.self) { kind in
                        Text(L10n.Deep.Locations.kindLabel(kind)).tag(kind)
                    }
                }
                TextField(
                    L10n.Deep.Locations.physicalPlace, text: $draft.physicalPlace
                )
                TextField(L10n.Deep.Locations.note, text: $draft.note)
                Picker(L10n.Deep.Locations.cover, selection: $draft.coverVariantID) {
                    Text(L10n.Deep.Locations.coverNone).tag(String?.none)
                    ForEach(coverCandidates, id: \.identity.variantID) { summary in
                        Text(verbatim: summary.name)
                            .tag(Optional(summary.identity.variantID))
                    }
                }
                TextField(L10n.Deep.Locations.targetCopies, text: $targetText)
                    .keyboardType(.numberPad)
                TextField(L10n.Deep.Locations.pocketsPerPage, text: $pocketsText)
                    .keyboardType(.numberPad)
            }
            .navigationTitle(draft.name.isEmpty
                ? L10n.Deep.Locations.add : L10n.Deep.Locations.edit)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Common.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Common.done) {
                        var saved = draft
                        saved.targetCopies = Int(targetText)
                            .flatMap { $0 > 0 ? $0 : nil }
                        saved.pocketsPerPage = Int(pocketsText)
                            .flatMap { $0 > 0 ? $0 : nil }
                        onSave(saved)
                        dismiss()
                    }
                    .disabled(
                        draft.name.trimmingCharacters(in: .whitespaces).isEmpty
                    )
                }
            }
        }
    }
}

private struct AddLedgerEntrySheet: View {
    @Environment(\.appTheme) private var appTheme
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
                        .foregroundStyle(appTheme.palette.textSecondary)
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
