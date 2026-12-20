import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Entry row in deck competition (Mazzi → Competizione → Testing lab).
struct TestingLabSectionView: View {
    let deck: Deck
    let format: DeckFormat
    let model: DeckCompetitionViewModel
    let matchRepository: MatchRecordRepository
    let tournamentRepository: TournamentRepository?
    let aiWorkspace: AICoachingWorkspace?
    let logger: AppLogger?

    var body: some View {
        Section {
            NavigationLink {
                TestingLabView(
                    deck: deck, format: format, model: model,
                    matchRepository: matchRepository,
                    tournamentRepository: tournamentRepository,
                    aiWorkspace: aiWorkspace, logger: logger
                )
            } label: {
                Label(
                    L10n.Decks.Competition.Testing.open,
                    systemImage: "flask"
                )
            }
            .accessibilityIdentifier("testingLab.open")
        } header: {
            Text(L10n.Decks.Competition.Testing.sectionTitle)
        }
    }
}

/// v1.2 Testing lab: gauntlet coverage per exact variant, descriptive
/// diff vs a declared Limitless sample, and per-match AI game review.
/// Native List/Form components throughout (Liquid Glass), Studio pulito
/// tokens for content emphasis only.
struct TestingLabView: View {
    @Environment(\.appTheme) private var appTheme
    @State private var viewModel: TestingLabViewModel
    @State private var showingAddTarget = false
    private let aiWorkspace: AICoachingWorkspace?
    private let reviewRepository: UserDefaultsTestingLabRepository
    private let logger: AppLogger?

    init(
        deck: Deck, format: DeckFormat, model: DeckCompetitionViewModel,
        matchRepository: MatchRecordRepository,
        tournamentRepository: TournamentRepository?,
        aiWorkspace: AICoachingWorkspace?, logger: AppLogger?
    ) {
        let repository = UserDefaultsTestingLabRepository()
        reviewRepository = repository
        self.aiWorkspace = aiWorkspace
        self.logger = logger
        _viewModel = State(initialValue: TestingLabViewModel(
            deck: deck, format: format, model: model,
            gauntletRepository: repository,
            matchRepository: matchRepository,
            tournamentRepository: tournamentRepository,
            logger: logger
        ))
    }

    var body: some View {
        List {
            introSection
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.warning)
                }
            }
            gauntletSection
            metaSection
            reviewSection
        }
        .navigationTitle(L10n.Decks.Competition.Testing.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadTargets() }
        .sheet(isPresented: $showingAddTarget) {
            AddGauntletTargetView { name, games in
                Task { await viewModel.addTarget(name: name, targetGames: games) }
            }
        }
    }

    private var introSection: some View {
        Section {
            Text(L10n.Decks.Competition.Testing.intro)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            if let variant = viewModel.selectedVariant {
                Label(
                    L10n.Decks.Competition.Testing.variantScope(variant.name),
                    systemImage: "square.stack.3d.up"
                )
                .font(.caption)
            } else {
                Label(
                    L10n.Decks.Competition.Testing.deckScope,
                    systemImage: "square.stack.3d.up"
                )
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }

    // MARK: - Gauntlet

    private var gauntletSection: some View {
        Section {
            if viewModel.coverage.isEmpty {
                Text(L10n.Decks.Competition.Testing.Gauntlet.empty)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            ForEach(Array(viewModel.coverage.enumerated()), id: \.element.id) { index, coverage in
                gauntletRow(coverage, isPriority: index == 0 && !coverage.isCovered)
            }
            Button {
                showingAddTarget = true
            } label: {
                Label(L10n.Decks.Competition.Testing.Gauntlet.add, systemImage: "plus")
            }
            .accessibilityIdentifier("testingLab.gauntlet.add")
            if viewModel.metaSnapshot != nil {
                Button {
                    Task { await viewModel.seedGauntletFromMeta() }
                } label: {
                    Label(
                        L10n.Decks.Competition.Testing.Gauntlet.seedFromMeta,
                        systemImage: "chart.bar.xaxis"
                    )
                }
                .accessibilityIdentifier("testingLab.gauntlet.seed")
                if let seededCount = viewModel.seededCount {
                    Text(L10n.Decks.Competition.Testing.Gauntlet.seeded(seededCount))
                        .font(.caption)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
            } else {
                Text(L10n.Decks.Competition.Testing.Gauntlet.seedHint)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        } header: {
            Text(L10n.Decks.Competition.Testing.Gauntlet.title)
        } footer: {
            Text(L10n.Decks.Competition.Testing.Gauntlet.intro)
        }
    }

    private func gauntletRow(_ coverage: GauntletCoverage, isPriority: Bool) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            HStack {
                Text(verbatim: coverage.target.archetypeName)
                    .font(.headline)
                Spacer()
                Text(L10n.Decks.Competition.Testing.Gauntlet.coverage(
                    coverage.playedGames, coverage.target.targetGames
                ))
                .monospacedDigit()
                .foregroundStyle(appTheme.palette.textSecondary)
                gauntletMenu(coverage)
            }
            ProgressView(value: coverage.coverageFraction)
                .accessibilityLabel(L10n.Decks.Competition.Testing.Gauntlet.coverage(
                    coverage.playedGames, coverage.target.targetGames
                ))
            HStack(spacing: PTLSpacing.sm) {
                Text(L10n.Decks.Competition.record(coverage.record))
                    .monospacedDigit()
                if coverage.isCovered {
                    Label(
                        L10n.Decks.Competition.Testing.Gauntlet.covered,
                        systemImage: "checkmark.circle"
                    )
                    .foregroundStyle(appTheme.palette.success)
                } else {
                    Text(L10n.Decks.Competition.Testing.Gauntlet.remaining(coverage.remainingGames))
                }
                if isPriority {
                    Label(
                        L10n.Decks.Competition.Testing.Gauntlet.priorityNext,
                        systemImage: "arrow.up.circle"
                    )
                    .foregroundStyle(appTheme.palette.accent)
                }
            }
            .font(.caption)
            .foregroundStyle(appTheme.palette.textSecondary)
            HStack(spacing: PTLSpacing.sm) {
                if let share = coverage.target.metaSharePercent {
                    Text(L10n.Decks.Competition.Testing.Gauntlet.metaShare(
                        (share / 100).formatted(.percent.precision(.fractionLength(0...1)))
                    ))
                }
                Text(coverage.target.source == .meta
                    ? L10n.Decks.Competition.Testing.Gauntlet.sourceMeta
                    : L10n.Decks.Competition.Testing.Gauntlet.sourceManual)
                if let label = coverage.target.referenceListLabel, !label.isEmpty {
                    Text(verbatim: label)
                }
            }
            .font(.caption2)
            .foregroundStyle(appTheme.palette.textSecondary)
        }
        .accessibilityIdentifier("testingLab.gauntlet.row")
    }

    private func gauntletMenu(_ coverage: GauntletCoverage) -> some View {
        Menu {
            Button(L10n.Decks.Competition.Testing.Gauntlet.recordWin) {
                Task { await viewModel.recordResult(against: coverage.target, outcome: .win) }
            }
            Button(L10n.Decks.Competition.Testing.Gauntlet.recordLoss) {
                Task { await viewModel.recordResult(against: coverage.target, outcome: .loss) }
            }
            Button(L10n.Decks.Competition.Testing.Gauntlet.recordTie) {
                Task { await viewModel.recordResult(against: coverage.target, outcome: .tie) }
            }
            Divider()
            Button(L10n.Decks.Competition.Testing.Gauntlet.increaseTarget) {
                Task { await viewModel.adjustTarget(coverage.target, by: 1) }
            }
            Button(L10n.Decks.Competition.Testing.Gauntlet.decreaseTarget) {
                Task { await viewModel.adjustTarget(coverage.target, by: -1) }
            }
            Button(L10n.Decks.Competition.Testing.Gauntlet.delete, role: .destructive) {
                Task { await viewModel.deleteTarget(coverage.target) }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel(coverage.target.archetypeName)
        .accessibilityIdentifier("testingLab.gauntlet.menu")
    }

    // MARK: - Diff vs meta

    private var metaSection: some View {
        Section {
            if !viewModel.hasTournamentRepository {
                Text(L10n.Decks.Competition.Testing.Meta.unavailable)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            } else if viewModel.metaSnapshot == nil {
                Button {
                    Task { await viewModel.loadMeta() }
                } label: {
                    if viewModel.isLoadingMeta {
                        HStack(spacing: PTLSpacing.xs) {
                            ProgressView()
                            Text(L10n.Decks.Competition.Testing.Meta.loading)
                        }
                    } else {
                        Label(
                            L10n.Decks.Competition.Testing.Meta.load,
                            systemImage: "arrow.down.circle"
                        )
                    }
                }
                .disabled(viewModel.isLoadingMeta)
                .accessibilityIdentifier("testingLab.meta.load")
                if viewModel.metaFailed {
                    Label(
                        L10n.Decks.Competition.Testing.Meta.failed,
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.warning)
                }
            } else {
                metaContent
            }
        } header: {
            Text(L10n.Decks.Competition.Testing.Meta.title)
        } footer: {
            Text(L10n.Decks.Competition.Testing.Meta.intro)
        }
    }

    @ViewBuilder
    private var metaContent: some View {
        Picker(
            L10n.Decks.Competition.Testing.Meta.chooseArchetype,
            selection: $viewModel.selectedArchetypeName
        ) {
            ForEach(viewModel.archetypeOptions, id: \.self) { name in
                Text(verbatim: name).tag(Optional(name))
            }
        }
        .accessibilityIdentifier("testingLab.meta.archetype")
        if let diff = viewModel.metaDiff {
            sampleDeclaration(diff)
            if diff.sampleLists == 0 {
                Text(L10n.Decks.Competition.Testing.Meta.noLists)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            } else {
                if diff.isSmallSample {
                    Label(
                        L10n.Decks.Competition.Testing.Meta.smallSample,
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.warning)
                }
                diffGroup(
                    title: L10n.Decks.Competition.Testing.Meta.fieldOnly,
                    rows: diff.rows(classification: .fieldOnly)
                )
                diffGroup(
                    title: L10n.Decks.Competition.Testing.Meta.variantOnly,
                    rows: diff.rows(classification: .variantOnly)
                )
                diffGroup(
                    title: L10n.Decks.Competition.Testing.Meta.shared,
                    rows: diff.rows(classification: .shared)
                )
                Text(L10n.Decks.Competition.Testing.Meta.descriptiveNote)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }

    private func sampleDeclaration(_ diff: MetaDeckDiff) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.xs) {
            Text(L10n.Decks.Competition.Testing.Meta.sampleTitle)
                .font(.caption.weight(.semibold))
            Text(L10n.Decks.Competition.Testing.Meta.sampleFormat(diff.descriptor.format.displayName))
            Text(L10n.Decks.Competition.Testing.Meta.sampleWindow(
                diff.descriptor.windowStart.formatted(date: .abbreviated, time: .omitted),
                diff.descriptor.windowEnd.formatted(date: .abbreviated, time: .omitted)
            ))
            Text(L10n.Decks.Competition.Testing.Meta.sampleEvents(diff.descriptor.eventCount))
            Text(L10n.Decks.Competition.Testing.Meta.samplePlayers(diff.descriptor.sampledPlayers))
            Text(L10n.Decks.Competition.Testing.Meta.sampleLists(diff.sampleLists))
            if diff.excludedLists > 0 {
                Text(L10n.Decks.Competition.Testing.Meta.excludedLists(diff.excludedLists))
            }
        }
        .font(.caption)
        .foregroundStyle(appTheme.palette.textSecondary)
        .accessibilityIdentifier("testingLab.meta.sample")
    }

    @ViewBuilder
    private func diffGroup(title: String, rows: [MetaDiffRow]) -> some View {
        if !rows.isEmpty {
            Text(verbatim: title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(appTheme.palette.textSecondary)
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    HStack {
                        Text(verbatim: row.cardName)
                        Spacer()
                        Text(L10n.Decks.Competition.Testing.Meta.variantCopies(row.variantQuantity))
                            .monospacedDigit()
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    HStack(spacing: PTLSpacing.sm) {
                        Text(L10n.Decks.Competition.Testing.Meta.inclusion(
                            row.inclusionRate.formatted(.percent.precision(.fractionLength(0))),
                            row.listsIncluding, row.sampleLists
                        ))
                        .monospacedDigit()
                        if let minCopies = row.fieldMinCopies,
                           let maxCopies = row.fieldMaxCopies,
                           let average = row.fieldAverageCopies {
                            Text(L10n.Decks.Competition.Testing.Meta.fieldCopies(
                                minCopies, maxCopies,
                                average.formatted(.number.precision(.fractionLength(1)))
                            ))
                            .monospacedDigit()
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
                }
                .accessibilityIdentifier("testingLab.meta.row")
            }
        }
    }

    // MARK: - AI game review

    private var reviewSection: some View {
        Section {
            if viewModel.reviewableMatches.isEmpty {
                Text(L10n.Decks.Competition.Testing.Review.empty)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            ForEach(viewModel.reviewableMatches) { match in
                NavigationLink {
                    GameReviewView(
                        match: match, workspace: aiWorkspace,
                        reviewRepository: reviewRepository, logger: logger
                    )
                } label: {
                    HStack {
                        Text(verbatim: match.opponentArchetype.name)
                        Spacer()
                        Text(L10n.Decks.Competition.outcome(match.outcome))
                            .foregroundStyle(appTheme.palette.textSecondary)
                        Text(match.playedAt, format: .dateTime.day().month())
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                }
                .accessibilityIdentifier("testingLab.review.row")
            }
        } header: {
            Text(L10n.Decks.Competition.Testing.Review.title)
        } footer: {
            Text(L10n.Decks.Competition.Testing.Review.intro)
        }
    }
}

private struct AddGauntletTargetView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var targetGames = 5
    let onSave: (String, Int) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField(
                    L10n.Decks.Competition.Testing.Gauntlet.archetypeName,
                    text: $name
                )
                .accessibilityIdentifier("testingLab.gauntlet.name")
                Stepper(
                    value: $targetGames,
                    in: GauntletTarget.targetGamesRange
                ) {
                    LabeledContent(L10n.Decks.Competition.Testing.Gauntlet.targetGames) {
                        Text(targetGames, format: .number).monospacedDigit()
                    }
                }
            }
            .navigationTitle(L10n.Decks.Competition.Testing.Gauntlet.add)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.Decks.Competition.Testing.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.Decks.Competition.Testing.save) {
                        onSave(name, targetGames)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("testingLab.gauntlet.save")
                }
            }
        }
    }
}
