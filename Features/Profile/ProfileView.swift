import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Where profile dashboard cards lead. RootView owns tab selection and
/// sheet dismissal; the profile only declares intent.
struct ProfileNavigationActions {
    var openDecks: () -> Void
    var openCollection: () -> Void
    var openHome: () -> Void
}

/// Profile dashboard reached from the top-bar avatar. Settings is a
/// prominent CTA right under the header; every number below is real
/// local data, with cached-price limits declared on the value card.
struct ProfileView<SettingsDestination: View>: View {
    @Environment(\.appTheme) private var appTheme
    @Environment(AppAppearance.self) private var appearance: AppAppearance?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: ProfileViewModel
    /// False until the first dashboard load lands: before that the
    /// dashboard area is a shimmer skeleton, never a spinner over
    /// zeroed cards. Refreshes keep the loaded content on screen.
    @State private var hasLoadedOnce = false

    private let dependencies: ProfileDependencies
    private let actions: ProfileNavigationActions
    private let settingsDestination: () -> SettingsDestination

    init(
        dependencies: ProfileDependencies,
        actions: ProfileNavigationActions,
        @ViewBuilder settingsDestination: @escaping () -> SettingsDestination
    ) {
        _viewModel = State(initialValue: ProfileViewModel(dependencies: dependencies))
        self.dependencies = dependencies
        self.actions = actions
        self.settingsDestination = settingsDestination
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PTLSpacing.section) {
                header
                settingsCTA
                myCollectionEntry
                if let appearance {
                    themeStrip(appearance)
                }
                if let errorMessage = viewModel.errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(appTheme.palette.warning)
                }
                if hasLoadedOnce {
                    dashboardGrid
                    systemCard
                } else {
                    loadingSkeleton
                }
            }
            .padding(.horizontal, PTLSpacing.screen)
            .padding(.top, PTLSpacing.sm)
            .padding(.bottom, PTLSpacing.xl)
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
        }
        .background(appTheme.palette.background)
        .navigationTitle(L10n.Profile.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        await viewModel.load()
        if !Task.isCancelled { hasLoadedOnce = true }
    }

    private var loadingSkeleton: some View {
        VStack(spacing: PTLSpacing.sm) {
            ForEach(0 ..< 4, id: \.self) { _ in
                PTLSkeletonCard()
            }
        }
        .accessibilityHidden(true)
    }

    private var header: some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.md) {
                HStack(spacing: PTLSpacing.md) {
                    avatar
                    VStack(alignment: .leading, spacing: 2) {
                        Text(headerName)
                            .font(PTLTypography.title2)
                            .foregroundStyle(appTheme.palette.textPrimary)
                        Text(headerSubtitle)
                            .font(.subheadline)
                            .foregroundStyle(appTheme.palette.textSecondary)
                    }
                    Spacer()
                }
                if let playIdentityLine {
                    Label(playIdentityLine, systemImage: "person.text.rectangle")
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                }
                HStack {
                    headerStat(
                        title: L10n.Profile.matches,
                        value: "\(viewModel.dashboard.matchCount)"
                    )
                    Spacer()
                    headerStat(
                        title: L10n.Profile.wins,
                        value: "\(viewModel.dashboard.wins)"
                    )
                    Spacer()
                    headerStat(
                        title: L10n.Profile.winRate,
                        value: winRateText
                    )
                }
            }
        }
    }

    private var headerName: String {
        viewModel.displayName.isEmpty ? L10n.Profile.trainer : viewModel.displayName
    }

    /// Player ID and age division from the Play! identity, when set.
    /// Edited in Settings (or in the deck list export sheet).
    private var playIdentityLine: String? {
        let profile = viewModel.profile
        var parts: [String] = []
        if !profile.playerID.isEmpty {
            parts.append("\(L10n.Settings.Profile.playerIDLabel) \(profile.playerID)")
        }
        if let division = profile.effectiveAgeDivision() {
            parts.append(division.displayName)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var headerSubtitle: String {
        let format = viewModel.profile.competitiveFormat.rawValue.capitalized
        return "\(L10n.Profile.trainer) · \(format)"
    }

    private var winRateText: String {
        guard let winRate = viewModel.dashboard.winRate else { return "—" }
        return winRate.formatted(.percent.precision(.fractionLength(0)))
    }

    private var avatar: some View {
        ZStack {
            Circle()
                .fill(appTheme.palette.accent)
                .frame(width: 64, height: 64)
            if let initial = viewModel.displayName.first {
                Text(verbatim: String(initial).uppercased())
                    .font(PTLTypography.title)
                    .foregroundStyle(appTheme.palette.onAccent)
            } else {
                Image(systemName: "person.fill")
                    .font(PTLTypography.title2)
                    .foregroundStyle(appTheme.palette.onAccent)
            }
        }
        .accessibilityHidden(true)
    }

    private func headerStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
            Text(verbatim: value)
                .font(PTLTypography.metricSmall)
                .monospacedDigit()
                .foregroundStyle(appTheme.palette.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    private var settingsCTA: some View {
        NavigationLink {
            settingsDestination()
        } label: {
            HStack(spacing: PTLSpacing.sm) {
                Image(systemName: "gearshape.fill")
                Text(L10n.Profile.settingsCTA)
                    .font(PTLTypography.headline)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(appTheme.palette.onAccent)
            .padding(PTLSpacing.md)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                appTheme.palette.accent,
                in: RoundedRectangle(cornerRadius: appTheme.cornerRadius)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("profile.settings")
    }

    /// Instant theme switch right from the profile: tapping a swatch
    /// applies and persists the theme app-wide in the same frame;
    /// the full gallery with live previews lives in Settings.
    private func themeStrip(_ appearance: AppAppearance) -> some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                HStack {
                    Label(L10n.Appearance.title, systemImage: "paintpalette")
                        .font(PTLTypography.headline)
                        .foregroundStyle(appTheme.palette.textPrimary)
                    Spacer()
                    Text(appearance.theme.localizedName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appTheme.palette.accentText)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: PTLSpacing.sm) {
                        ForEach(AppTheme.allCases, id: \.self) { theme in
                            themeSwatch(theme, appearance: appearance)
                        }
                    }
                    .padding(.vertical, PTLSpacing.xxs)
                }
            }
        }
    }

    private func themeSwatch(_ theme: AppTheme, appearance: AppAppearance) -> some View {
        let isSelected = appearance.theme == theme
        return Button {
            appearance.theme = theme
        } label: {
            VStack(spacing: PTLSpacing.xxs) {
                ZStack {
                    Circle()
                        .fill(PTLGradient.hero(for: theme))
                        .frame(width: 44, height: 44)
                    Image(systemName: theme.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.palette.heroText)
                    if isSelected {
                        Circle()
                            .strokeBorder(theme.palette.accent, lineWidth: 2)
                            .frame(width: 52, height: 52)
                    }
                }
                .frame(width: 52, height: 52)
                Text(theme.localizedName)
                    .font(.caption2)
                    .foregroundStyle(
                        isSelected ? appTheme.palette.textPrimary : appTheme.palette.textSecondary
                    )
                    .lineLimit(1)
            }
            .frame(width: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(theme.localizedName)
        .accessibilityHint(L10n.Appearance.tapToApply)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
    }

    /// Entry to "La mia collezione" (all owned cards) without
    /// leaving the profile sheet; the collection/value dashboard
    /// cards below still jump to the Collezione tab.
    private var myCollectionEntry: some View {
        NavigationLink {
            MyCollectionView(
                cardRepository: dependencies.cardRepository,
                cardOwnershipRepository: dependencies.cardOwnershipRepository,
                cardSetRepository: dependencies.cardSetRepository,
                cardPricingRepository: dependencies.cardPricingRepository,
                deckRepository: dependencies.deckRepository,
                preferredLanguage: viewModel.profile.cardLanguage,
                logger: dependencies.logger
            )
        } label: {
            HStack(spacing: PTLSpacing.md) {
                Image(systemName: "rectangle.stack.fill")
                    .font(.title3)
                    .foregroundStyle(appTheme.palette.onAccent)
                    .frame(width: 44, height: 44)
                    .background(appTheme.palette.accent, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.MyCollection.title)
                        .font(PTLTypography.headline)
                        .foregroundStyle(appTheme.palette.textPrimary)
                    Text(L10n.MyCollection.entrySubtitle)
                        .font(.subheadline)
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
            .padding(PTLSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ptlCardSurface(
                background: appTheme.palette.surface,
                cornerRadius: appTheme.cornerRadius,
                shadow: .gridCell
            )
            .contentShape(RoundedRectangle(cornerRadius: appTheme.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("profile.myCollection")
    }

    private var dashboardGrid: some View {
        LazyVGrid(
            columns: gridColumns,
            alignment: .leading,
            spacing: PTLSpacing.sm
        ) {
            dashboardCard(
                title: L10n.Profile.activeDecks,
                systemImage: "square.stack.3d.up",
                value: "\(viewModel.dashboard.deckCount)",
                detail: "\(L10n.Profile.record) \(recordText)",
                action: actions.openDecks
            )
            dashboardCard(
                title: L10n.Profile.collection,
                systemImage: "rectangle.stack",
                value: viewModel.dashboard.collectionProgress
                    .formatted(.percent.precision(.fractionLength(0))),
                detail: L10n.Profile.ownedOfTotal(
                    owned: viewModel.dashboard.ownedPrintings,
                    total: viewModel.dashboard.totalPrintings
                ),
                action: actions.openCollection
            )
            dashboardCard(
                title: L10n.Profile.missingCards,
                systemImage: "cart",
                value: "\(viewModel.dashboard.missingCopies)",
                detail: L10n.Profile.missingHint,
                action: actions.openDecks
            )
            dashboardCard(
                title: L10n.Profile.watchlist,
                systemImage: "eye",
                value: "\(viewModel.dashboard.watchlistBelowThreshold)",
                detail: L10n.Profile.belowThreshold,
                action: actions.openDecks
            )
            dashboardCard(
                title: L10n.Profile.nextLeague,
                systemImage: "calendar",
                value: nextEventTitle,
                detail: nextEventDetail,
                action: actions.openHome
            )
            dashboardCard(
                title: L10n.Profile.estimatedValue,
                systemImage: "eurosign.circle",
                value: estimatedValueText,
                detail: L10n.Profile.pricedCopies(
                    priced: viewModel.dashboard.pricedOwnedCopies,
                    total: viewModel.dashboard.totalOwnedCopies
                ),
                action: actions.openCollection
            )
        }
    }

    private var gridColumns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible()), GridItem(.flexible())]
    }

    private var recordText: String {
        let dashboard = viewModel.dashboard
        return "\(dashboard.wins)-\(dashboard.losses)-\(dashboard.ties)"
    }

    private var nextEventTitle: String {
        guard let event = viewModel.dashboard.nextEvent else {
            return L10n.Profile.noUpcomingEvent
        }
        return event.startsAt.formatted(.dateTime.weekday(.wide).day().month())
    }

    private var nextEventDetail: String {
        guard let event = viewModel.dashboard.nextEvent else { return "" }
        return event.title
    }

    private var estimatedValueText: String {
        viewModel.dashboard.estimatedValueEUR
            .formatted(.currency(code: "EUR"))
    }

    private func dashboardCard(
        title: String,
        systemImage: String,
        value: String,
        detail: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            PTLCardContainer(padding: PTLSpacing.md) {
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    Label(title, systemImage: systemImage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(appTheme.palette.textSecondary)
                        .lineLimit(2)
                    Text(verbatim: value)
                        .font(PTLTypography.metricSmall)
                        .monospacedDigit()
                        .foregroundStyle(appTheme.palette.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(appTheme.palette.textSecondary)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var systemCard: some View {
        PTLCardContainer {
            VStack(alignment: .leading, spacing: PTLSpacing.sm) {
                Text(L10n.Profile.systemStatus)
                    .font(PTLTypography.headline)
                    .foregroundStyle(appTheme.palette.textPrimary)
                systemRow(
                    title: L10n.Profile.sync,
                    detail: viewModel.systemStatus.syncCompleted
                        ? L10n.Profile.syncDone : L10n.Profile.syncPending,
                    isOK: viewModel.systemStatus.syncCompleted
                )
                systemRow(
                    title: L10n.Profile.backup,
                    detail: L10n.Profile.backupAvailable,
                    isOK: viewModel.systemStatus.backupAvailable
                )
                systemRow(
                    title: L10n.Profile.cardTrader,
                    detail: integrationText(viewModel.systemStatus.cardTrader),
                    isOK: viewModel.systemStatus.cardTrader == .connected
                )
                systemRow(
                    title: L10n.Profile.gemini,
                    detail: integrationText(viewModel.systemStatus.gemini),
                    isOK: viewModel.systemStatus.gemini == .connected
                )
                if let bytes = viewModel.systemStatus.imageCacheBytes {
                    systemRow(
                        title: L10n.Profile.imageCache,
                        detail: ByteCountFormatter.string(
                            fromByteCount: bytes, countStyle: .file
                        ),
                        isOK: true
                    )
                }
                Text(L10n.Profile.cachedPricesHint)
                    .font(.caption)
                    .foregroundStyle(appTheme.palette.textSecondary)
            }
        }
    }

    private func integrationText(_ state: ProfileIntegrationState) -> String {
        switch state {
        case .off: L10n.Profile.off
        case .enabledWithoutKey: L10n.Profile.enabledNoKey
        case .connected: L10n.Profile.connected
        }
    }

    private func systemRow(title: String, detail: String, isOK: Bool) -> some View {
        HStack(spacing: PTLSpacing.sm) {
            Circle()
                .fill(isOK ? appTheme.palette.success : appTheme.palette.border)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appTheme.palette.textPrimary)
            Spacer()
            Text(detail)
                .font(.caption)
                .foregroundStyle(appTheme.palette.textSecondary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
