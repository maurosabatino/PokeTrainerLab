import PokeTrainerLabDomain
import SwiftUI
import PokeTrainerLabDesignSystem

/// Section header shared by the Home B dashboard sections.
struct HomeDashboardSectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(PTLTypography.headline)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Honest empty/unavailable state inside a dashboard card. The two
/// cases stay distinct: "nothing recorded" is never shown when the
/// underlying source simply could not be read.
struct HomeDashboardEmptyState: View {
    @Environment(\.appTheme) private var theme

    let title: String
    let message: String?
    let systemImage: String

    var body: some View {
        PTLCardContainer {
            HStack(alignment: .top, spacing: PTLSpacing.md) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(theme.palette.accentText)
                    .frame(width: 44, height: 44)
                    .background(
                        theme.palette.accentSoft,
                        in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                    )
                VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                    Text(title).font(PTLTypography.subheadlineSemibold)
                    if let message {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(theme.palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Real alerts only: copies missing from the active deck and watched
/// cards whose cached price is at/under threshold. When the watchlist
/// could not be fully checked against the cache, the section says so
/// instead of claiming there are no alerts.
struct HomeAlertsSectionView: View {
    @Environment(\.appTheme) private var theme

    let gaps: [CardGap]
    let missing: HomeMissingSummary
    let watchAlerts: [PriceWatchAlert]
    let watchlistChecked: Bool
    let watchlistUnavailable: Bool
    let priceWatchRepository: (any PriceWatchRepository)?
    let cardRepository: CardRepository?
    let cardOwnershipRepository: CardOwnershipRepository?
    let deckRepository: DeckRepository?
    let pricingProvider: (any CardPricingProvider)?
    let cardTraderWorkspace: CardTraderWorkspace?
    let logger: AppLogger?
    let onOpenDecks: () -> Void

    private var hasAlerts: Bool {
        missing.copies > 0 || !watchAlerts.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            HomeDashboardSectionHeader(title: L10n.Home.Dashboard.alertsTitle)
            if hasAlerts {
                PTLCardContainer {
                    VStack(spacing: PTLSpacing.md) {
                        if missing.copies > 0 {
                            missingRow
                        }
                        ForEach(Array(watchAlerts.prefix(4))) { alert in
                            if missing.copies > 0 || alert.id != watchAlerts.first?.id {
                                Divider()
                            }
                            watchRow(alert)
                        }
                    }
                }
                if !watchlistChecked {
                    uncheckedNote
                }
            } else if watchlistChecked && !watchlistUnavailable {
                HomeDashboardEmptyState(
                    title: L10n.Home.Dashboard.alertsEmpty,
                    message: nil,
                    systemImage: "checkmark.circle"
                )
            } else {
                HomeDashboardEmptyState(
                    title: L10n.Home.Dashboard.alertsWatchlistUnchecked,
                    message: nil,
                    systemImage: "tag"
                )
            }
        }
    }

    private var uncheckedNote: some View {
        Label(
            L10n.Home.Dashboard.alertsWatchlistUnchecked,
            systemImage: "info.circle"
        )
        .font(.footnote)
        .foregroundStyle(theme.palette.textSecondary)
    }

    private var missingRow: some View {
        Button(action: onOpenDecks) {
            alertRow(
                icon: "exclamationmark.triangle",
                title: L10n.Appearance.missing(missing.copies),
                subtitle: gaps.prefix(3).map(\.name).joined(separator: ", ")
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.alerts.missing")
    }

    @ViewBuilder
    private func watchRow(_ alert: PriceWatchAlert) -> some View {
        if let priceWatchRepository {
            NavigationLink {
                PriceWatchView(
                    repository: priceWatchRepository,
                    cardRepository: cardRepository,
                    cardOwnershipRepository: cardOwnershipRepository,
                    deckRepository: deckRepository,
                    pricingProvider: pricingProvider,
                    cardTraderWorkspace: cardTraderWorkspace,
                    logger: logger
                )
            } label: {
                watchRowContent(alert)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.alerts.watch.\(alert.id)")
        } else {
            watchRowContent(alert)
        }
    }

    private func watchRowContent(_ alert: PriceWatchAlert) -> some View {
        let price = alert.priceEUR.formatted(.currency(code: "EUR"))
        let threshold = alert.item.thresholdEUR.formatted(.currency(code: "EUR"))
        let detail = L10n.Home.Dashboard.watchAlertDetail(
            price: price, threshold: threshold
        )
        return alertRow(
            icon: "tag",
            title: alert.item.cardName,
            subtitle: "\(L10n.PriceWatch.belowThreshold) · \(detail)"
        )
    }

    private func alertRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: PTLSpacing.md) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(theme.palette.warning)
                .frame(width: 44, height: 44)
                .background(
                    theme.palette.warningSoft,
                    in: RoundedRectangle(cornerRadius: PTLCornerRadius.tile)
                )
            VStack(alignment: .leading, spacing: PTLSpacing.xs) {
                Text(title).font(PTLTypography.subheadlineSemibold)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(theme.palette.textSecondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(theme.palette.textSecondary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Next league/tournament carousel over the player's own upcoming
/// personal events, soonest first. Nothing is shown as scheduled
/// unless the player created it.
struct HomeUpcomingEventsSectionView: View {
    @Environment(\.appTheme) private var theme

    let events: [PersonalEvent]
    let isUnavailable: Bool
    let calendarWorkspace: PersonalCalendarWorkspace?

    var body: some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            header
            if events.isEmpty {
                emptyState
            } else {
                carousel
            }
        }
    }

    private var header: some View {
        HStack {
            HomeDashboardSectionHeader(title: L10n.Home.Dashboard.upcomingTitle)
            Spacer()
            if let calendarWorkspace {
                NavigationLink {
                    calendarView(calendarWorkspace)
                } label: {
                    Image(systemName: "arrow.up.right")
                        .font(.subheadline)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L10n.Calendar.title)
                .accessibilityIdentifier("home.upcoming.openCalendar")
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if isUnavailable {
            HomeDashboardEmptyState(
                title: L10n.Home.Dashboard.sectionUnavailable,
                message: nil,
                systemImage: "calendar.badge.exclamationmark"
            )
        } else {
            HomeDashboardEmptyState(
                title: L10n.Calendar.emptyTitle,
                message: L10n.Calendar.emptyDescription,
                systemImage: "calendar"
            )
        }
    }

    private var carousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: PTLSpacing.sm) {
                ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                    eventCard(event, isNext: index == 0)
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, PTLSpacing.xxs)
        }
        .scrollTargetBehavior(.viewAligned)
        .accessibilityIdentifier("home.upcoming.carousel")
    }

    @ViewBuilder
    private func eventCard(_ event: PersonalEvent, isNext: Bool) -> some View {
        if let calendarWorkspace {
            NavigationLink {
                calendarView(calendarWorkspace)
            } label: {
                eventCardContent(event, isNext: isNext)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.upcoming.event.\(event.id.uuidString)")
        } else {
            eventCardContent(event, isNext: isNext)
        }
    }

    private func calendarView(
        _ workspace: PersonalCalendarWorkspace
    ) -> PersonalCalendarView {
        PersonalCalendarView(
            repository: workspace.repository,
            reminderScheduler: workspace.reminderScheduler,
            deckRepository: workspace.deckRepository,
            logger: workspace.logger
        )
    }

    private func eventCardContent(_ event: PersonalEvent, isNext: Bool) -> some View {
        VStack(alignment: .leading, spacing: PTLSpacing.sm) {
            HStack(spacing: PTLSpacing.xs) {
                PTLBadge(L10n.Calendar.kindName(event.kind))
                if isNext {
                    PTLBadge(
                        L10n.Calendar.nextEvent,
                        foreground: theme.palette.successText,
                        background: theme.palette.successSoft
                    )
                }
            }
            Text(event.title)
                .font(PTLTypography.headline)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Label {
                Text(
                    event.startsAt,
                    format: .dateTime.weekday(.abbreviated).day().month().hour().minute()
                )
                .font(.subheadline.monospacedDigit())
            } icon: {
                Image(systemName: "clock")
            }
            .foregroundStyle(theme.palette.textSecondary)
            if let location = event.location, !location.isEmpty {
                Label(location, systemImage: "mappin.and.ellipse")
                    .font(.caption)
                    .foregroundStyle(theme.palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(PTLSpacing.md)
        .frame(width: 248, height: 168, alignment: .topLeading)
        .background(
            theme.palette.surface,
            in: RoundedRectangle(cornerRadius: theme.cornerRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: theme.cornerRadius)
                .strokeBorder(theme.palette.border.opacity(0.55), lineWidth: 1)
        }
        .ptlShadow(.subtle)
        .accessibilityElement(children: .combine)
    }
}
