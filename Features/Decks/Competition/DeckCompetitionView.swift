import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

struct DeckCompetitionView: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(\.tournamentWorkspace) private var tournaments
    @Environment(\.competitionRepository) private var competitionRepository
    @Environment(\.aiCoachingWorkspace) private var aiCoachingWorkspace
    private enum Editor: Identifiable {
        case match(MatchRecord)
        case matchup(MatchupEntry)

        var id: UUID {
            switch self {
            case .match(let record): record.id
            case .matchup(let entry): entry.id
            }
        }
    }

    @State private var model: DeckCompetitionViewModel
    @State private var editor: Editor?
    @State private var variantPendingDeletion: DeckVariant?
    @State private var variantPendingRename: DeckVariant?
    @State private var renameText = ""
    @State private var renameNotes = ""
    @State private var exportOutput: StatisticsFileExporter.Output?
    @State private var exportFailed = false

    private let deck: Deck
    private let format: DeckFormat
    private let logger: AppLogger?

    init(
        deck: Deck, format: DeckFormat,
        matchRepository: MatchRecordRepository, matchupRepository: MatchupMatrixRepository,
        variantRepository: DeckVariantRepository? = nil, logger: AppLogger? = nil,
        initialMatchDraft: MatchRecord? = nil
    ) {
        self.deck = deck
        self.format = format
        self.logger = logger
        // Siri/Shortcuts draft: editor opens prefilled, user confirms save.
        _editor = State(initialValue: initialMatchDraft.map(Editor.match))
        _model = State(initialValue: DeckCompetitionViewModel(
            deck: deck, matchRepository: matchRepository, matchupRepository: matchupRepository,
            variantRepository: variantRepository, logger: logger
        ))
    }

    var body: some View {
        List {
            if let error = model.errorMessage, editor == nil {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                    if !model.hasLoaded {
                        Button(L10n.Decks.Notes.retry) { Task { await model.load() } }
                    }
                }
            }
            if model.hasLoaded {
                DeckVariantSectionView(
                    model: model,
                    variantPendingDeletion: $variantPendingDeletion,
                    variantPendingRename: $variantPendingRename,
                    renameText: $renameText,
                    renameNotes: $renameNotes
                )
                statistics
                VariantComparisonSectionView(model: model)
                statisticsExport
                consistency
                if let competitionRepository {
                    TestingLabSectionView(
                        deck: deck, format: format, model: model,
                        matchRepository: competitionRepository,
                        tournamentRepository: tournaments?.repository,
                        aiWorkspace: aiCoachingWorkspace, logger: logger
                    )
                }
                matchHistory
                matchupMatrix
                if let aiCoachingWorkspace {
                    Section {
                        NavigationLink {
                            AICoachingView(
                                format: format, matches: model.matches,
                                variants: model.variants,
                                assessments: model.assessments,
                                workspace: aiCoachingWorkspace,
                                tournamentRepository: tournaments?.repository
                            )
                        } label: {
                            Label(
                                L10n.Decks.Competition.Coaching.open,
                                systemImage: "sparkles"
                            )
                        }
                        .accessibilityIdentifier("coaching.open")
                    } header: {
                        Text(L10n.Decks.Competition.Coaching.sectionTitle)
                    }
                }
                if let tournaments, let competitionRepository {
                    Section {
                        NavigationLink {
                            MetagameView(
                                repository: tournaments.repository, deck: deck, matchupRepository: competitionRepository,
                                logger: tournaments.logger
                            )
                        } label: {
                            Label(L10n.Tournaments.comparison, systemImage: "chart.bar.xaxis")
                        }
                        .accessibilityIdentifier("metagame.compare")
                    }
                }
                if let repository = competitionRepository as? PersonalTournamentRepository {
                    Section {
                        NavigationLink {
                            PersonalTournamentsView(repository: repository, logger: logger)
                        } label: {
                            Label(L10n.PersonalTournaments.title, systemImage: "list.number")
                        }
                        .accessibilityIdentifier("tournaments.personal.open")
                    }
                }
            } else if model.isWorking {
                ProgressView()
            }
        }
        .scrollContentBackground(.hidden)
        .background(appTheme.palette.background)
        .navigationTitle(L10n.Decks.Competition.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.hasLoaded {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        editor = .match(MatchRecord(
                            deckID: deck.id, deckVariantID: model.selectedVariant?.id,
                            opponentArchetype: DeckArchetype(name: ""), outcome: .win, format: format
                        ))
                    } label: {
                        Label(L10n.Decks.Competition.addMatch, systemImage: "plus")
                    }
                    .accessibilityIdentifier("competition.addMatch")
                }
            }
        }
        .disabled(model.isWorking && editor == nil)
        .task { await model.load() }
        .task(id: exportKey) { prepareExport() }
        .sheet(item: $editor) { edit in
            switch edit {
            case .match(let record):
                MatchEditorView(
                    record: record, model: model,
                    variants: model.selectableVariants, proposal: model.pendingProposal
                )
            case .matchup(let entry):
                MatchupEditorView(entry: entry, model: model)
            }
        }
        .alert(
            L10n.Decks.Competition.deleteVariantTitle,
            isPresented: Binding(
                get: { variantPendingDeletion != nil },
                set: { if !$0 { variantPendingDeletion = nil } }
            ),
            presenting: variantPendingDeletion
        ) { variant in
            Button(L10n.Decks.Competition.delete, role: .destructive) {
                Task { await model.deleteVariant(variant) }
            }
            Button(L10n.Decks.Create.cancel, role: .cancel) {}
        } message: { variant in
            Text(L10n.Decks.Competition.deleteVariantMessage(model.matchCount(for: variant)))
        }
        .alert(
            L10n.Decks.Competition.renameVariant,
            isPresented: Binding(
                get: { variantPendingRename != nil },
                set: { if !$0 { variantPendingRename = nil } }
            ),
            presenting: variantPendingRename
        ) { variant in
            TextField(L10n.Decks.Competition.variantName, text: $renameText)
            TextField(L10n.Decks.Notes.body, text: $renameNotes)
            Button(L10n.Decks.Notes.save) {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                let notes = renameNotes.trimmingCharacters(in: .whitespacesAndNewlines)
                Task {
                    await model.rename(variant, to: name.isEmpty ? variant.name : name, notes: notes.isEmpty ? nil : notes)
                }
            }
            Button(L10n.Decks.Create.cancel, role: .cancel) {}
        }
    }

    @ViewBuilder
    private var statistics: some View {
        Section {
            if model.matches.isEmpty {
                Text(L10n.Decks.Competition.emptyMatches)
                    .foregroundStyle(appTheme.palette.textSecondary)
            } else if let variant = model.selectedVariant {
                DeckMatchStatisticsRow(name: variant.name, statistics: model.selectedVariantStatistics)
                    .accessibilityIdentifier("competition.variantStatistics")
                if model.selectedVariantStatistics.isSmallSample,
                   model.selectedVariantStatistics.totalMatches > 0 {
                    Label(L10n.Decks.Competition.smallSample, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            } else {
                DeckMatchStatisticsRow(name: deck.name, statistics: model.statistics)
                    .accessibilityIdentifier("competition.overall")
            }
        } header: {
            Text(L10n.Decks.Competition.statistics)
        } footer: {
            if !model.matches.isEmpty {
                Text(L10n.Decks.Competition.rateExplanation)
            }
        }

        if model.selectedVariantFirstSecond.goingFirst.totalMatches > 0
            || model.selectedVariantFirstSecond.goingSecond.totalMatches > 0 {
            Section(L10n.Decks.Competition.firstSecond) {
                DeckMatchStatisticsRow(
                    name: L10n.Decks.Competition.goingFirst,
                    statistics: model.selectedVariantFirstSecond.goingFirst
                )
                DeckMatchStatisticsRow(
                    name: L10n.Decks.Competition.goingSecond,
                    statistics: model.selectedVariantFirstSecond.goingSecond
                )
            }
        }

        if !model.byArchetype.isEmpty {
            Section(L10n.Decks.Competition.byArchetype) {
                ForEach(model.byArchetype, id: \.name) { group in
                    DeckMatchStatisticsRow(name: group.name, statistics: group.stats)
                }
            }
        }
        if !model.byEvent.isEmpty {
            Section(L10n.Decks.Competition.byEvent) {
                ForEach(model.byEvent, id: \.name) { group in
                    DeckMatchStatisticsRow(name: group.name, statistics: group.stats)
                }
            }
        }
        if model.selectedVariant != nil, !model.matches.isEmpty {
            Section(L10n.Decks.Competition.deckAndGlobal) {
                DeckMatchStatisticsRow(name: deck.name, statistics: model.statistics)
                DeckMatchStatisticsRow(
                    name: L10n.Decks.Competition.globalStatistics,
                    statistics: model.globalStatistics
                )
            }
        }
    }

    /// Consistency aggregates from the selected variant's battle logs.
    /// Every rate shows its denominator; excluded matches are declared.
    @ViewBuilder
    private var consistency: some View {
        let analytics = model.consistencyAnalytics
        if analytics.analyzedMatches > 0 {
            Section {
                Text(L10n.Decks.Competition.consistencyAnalyzed(
                    analytics.analyzedMatches, analytics.excludedMatches
                ))
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
                .accessibilityIdentifier("competition.consistency")
                rateRow(L10n.Decks.Competition.mulliganRate, analytics.mulliganRate)
                rateRow(L10n.Decks.Competition.benchSetupRate, analytics.benchSetupRate)
                rateRow(L10n.Decks.Competition.loneActiveRate, analytics.loneActiveRate)
                averageRow(L10n.Decks.Competition.averageBench, analytics.averageBenchAtSetup)
                rateRow(L10n.Decks.Competition.firstPrizeRate, analytics.firstPrizeRate)
                averageRow(L10n.Decks.Competition.averageFirstPrizeTurn, analytics.averageFirstPrizeTurn)
                averageRow(L10n.Decks.Competition.averagePrizesTaken, analytics.averagePrizesTaken)
                averageRow(L10n.Decks.Competition.averagePrizesConceded, analytics.averagePrizesConceded)
                averageRow(L10n.Decks.Competition.averageTurns, analytics.averageTurnsPlayed)
                ForEach(analytics.openingActive.prefix(5)) { opening in
                    DeckMatchStatisticsRow(
                        name: L10n.Decks.Competition.openingActive(opening.pokemon),
                        statistics: opening.statistics
                    )
                }
            } header: {
                Text(L10n.Decks.Competition.consistencyTitle)
            } footer: {
                Text(L10n.Decks.Competition.consistencyExplanation)
            }
        }
    }

    @ViewBuilder
    private func rateRow(_ title: String, _ rate: RateMetric) -> some View {
        if let value = rate.value {
            LabeledContent(title) {
                Text(L10n.Decks.Competition.rateWithCount(
                    value.formatted(.percent.precision(.fractionLength(0))),
                    rate.numerator, rate.denominator
                ))
                .monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private func averageRow(_ title: String, _ average: AverageMetric) -> some View {
        if let value = average.value {
            LabeledContent(title) {
                Text(L10n.Decks.Competition.metricWithCount(
                    value.formatted(.number.precision(.fractionLength(1))),
                    average.count
                ))
                .monospacedDigit()
            }
        }
    }

    /// CSV/PDF export of the same aggregates shown above, via ShareLink.
    /// Files are regenerated whenever the recorded data changes.
    @ViewBuilder
    private var statisticsExport: some View {
        if !model.matches.isEmpty {
            Section {
                if let exportOutput {
                    ShareLink(item: exportOutput.csvURL) {
                        Label(L10n.Decks.Competition.exportCSV, systemImage: "tablecells")
                    }
                    .accessibilityIdentifier("competition.exportCSV")
                    ShareLink(item: exportOutput.pdfURL) {
                        Label(L10n.Decks.Competition.exportPDF, systemImage: "doc.richtext")
                    }
                    .accessibilityIdentifier("competition.exportPDF")
                } else if exportFailed {
                    Label(L10n.Common.errorTitle, systemImage: "exclamationmark.triangle")
                    Button(L10n.Common.retry) { prepareExport() }
                } else {
                    ProgressView()
                }
            } header: {
                Text(L10n.Decks.Competition.exportTitle)
            } footer: {
                Text(L10n.Decks.Competition.exportFooter)
            }
        }
    }

    private var exportKey: String {
        let matchKey = model.matches
            .map { "\($0.id.uuidString):\($0.outcome.rawValue):\($0.deckVariantID?.uuidString ?? "-")" }
            .joined(separator: ",")
        return "\(matchKey)|\(model.selectedVariant?.id.uuidString ?? "-")"
    }

    private func prepareExport() {
        let rows = ExportMatchStatisticsUseCase().rows(
            .init(slices: model.statisticsExportSlices())
        )
        let subtitle = Date().formatted(date: .abbreviated, time: .omitted)
        do {
            exportOutput = try StatisticsFileExporter().export(.init(
                title: "\(L10n.Decks.Competition.statistics) · \(deck.name)",
                subtitle: subtitle,
                rows: rows,
                generatedAt: Date()
            ))
            exportFailed = false
        } catch {
            logger?.error("Statistics export failed: \(error)")
            exportOutput = nil
            exportFailed = true
        }
    }

    private var matchHistory: some View {
        Section(L10n.Decks.Competition.history) {
            ForEach(model.matches) { match in
                Button { editor = .match(match) } label: {
                    VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                        LabeledContent(match.opponentArchetype.name, value: L10n.Decks.Competition.outcome(match.outcome))
                        Text(match.playedAt, format: .dateTime.day().month().year())
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                        Text(verbatim: [match.format.displayName, match.event].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("competition.match")
                .swipeActions(allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        Task { await model.delete(match) }
                    } label: {
                        Label(L10n.Decks.Competition.delete, systemImage: "trash")
                    }
                }
            }
        }
    }

    private var matchupMatrix: some View {
        Section(L10n.Decks.Competition.matrix) {
            ForEach(model.assessments) { entry in
                Button { editor = .matchup(entry) } label: {
                    VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                        LabeledContent(entry.opponentArchetype.name, value: L10n.Decks.Competition.assessment(entry.assessment))
                        if let notes = entry.notes {
                            Text(notes)
                                .font(.caption)
                                .foregroundStyle(appTheme.palette.textSecondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("competition.matchup")
                .swipeActions(allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        Task { await model.delete(entry) }
                    } label: {
                        Label(L10n.Decks.Competition.delete, systemImage: "trash")
                    }
                }
            }
            Button {
                editor = .matchup(MatchupEntry(
                    deckID: deck.id, opponentArchetype: DeckArchetype(name: ""), assessment: .even
                ))
            } label: {
                Label(L10n.Decks.Competition.addMatchup, systemImage: "plus")
            }
            .accessibilityIdentifier("competition.addMatchup")
        }
    }
}

struct DeckMatchStatisticsRow: View {
    @Environment(\.appTheme) private var appTheme
    let name: String
    let statistics: MatchStatistics

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            LabeledContent {
                Text(statistics.winRate, format: .percent.precision(.fractionLength(0...1)))
                    .monospacedDigit()
            } label: {
                Text(name)
                    .font(.subheadline.weight(.semibold))
            }
            Text(L10n.Decks.Competition.record(statistics))
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            if let interval = statistics.winRateWilsonInterval {
                Text(L10n.Decks.Competition.wilsonInterval(
                    statistics.totalMatches,
                    interval.lowerBound.formatted(.percent.precision(.fractionLength(0))),
                    interval.upperBound.formatted(.percent.precision(.fractionLength(0)))
                ))
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }
}

#Preview {
    let deck = Deck(name: "Dragapult ex")
    let repository = PreviewCompetitionRepository(deckID: deck.id)
    return NavigationStack {
        DeckCompetitionView(
            deck: deck, format: .standard, matchRepository: repository,
            matchupRepository: repository, variantRepository: repository
        )
    }
}

private actor PreviewCompetitionRepository: MatchRecordRepository, MatchupMatrixRepository, DeckVariantRepository {
    private var records: [MatchRecord]
    private var assessments: [MatchupEntry]

    init(deckID: Deck.ID) {
        let opponent = DeckArchetype(name: "Gardevoir ex")
        records = [MatchRecord(deckID: deckID, opponentArchetype: opponent, outcome: .win, event: "League Cup")]
        assessments = [MatchupEntry(deckID: deckID, opponentArchetype: opponent, assessment: .even)]
    }

    func matches() -> [MatchRecord] { records }
    func match(id: MatchRecord.ID) -> MatchRecord? { records.first { $0.id == id } }
    func matches(deckID: Deck.ID) -> [MatchRecord] { records.filter { $0.deckID == deckID } }
    func matches(in dateRange: ClosedRange<Date>) -> [MatchRecord] { records.filter { dateRange.contains($0.playedAt) } }
    func save(_ match: MatchRecord) {
        records.removeAll { $0.id == match.id }
        records.append(match)
    }

    func delete(id: MatchRecord.ID) { records.removeAll { $0.id == id } }
    func entries(deckID: Deck.ID) -> [MatchupEntry] { assessments.filter { $0.deckID == deckID } }
    func save(_ entry: MatchupEntry) {
        assessments.removeAll {
            $0.id == entry.id || ($0.deckID == entry.deckID && $0.opponentArchetype.normalized == entry.opponentArchetype.normalized)
        }
        assessments.append(entry)
    }

    func deleteEntry(id: MatchupEntry.ID) { assessments.removeAll { $0.id == id } }
    func variants(deckID: Deck.ID) -> [DeckVariant] { [] }
    func allVariants() -> [DeckVariant] { [] }
    func save(_ variant: DeckVariant) {}
    func deleteVariant(id: DeckVariant.ID) {}
}
