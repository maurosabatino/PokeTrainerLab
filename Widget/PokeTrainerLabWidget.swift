import ActivityKit
import SwiftUI
import WidgetKit

struct WidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct WidgetTimelineProvider: TimelineProvider {
    private let store = WidgetSnapshotStore()

    func placeholder(in context: Context) -> WidgetEntry {
        WidgetEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (WidgetEntry) -> Void) {
        completion(WidgetEntry(date: Date(), snapshot: store.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetEntry>) -> Void) {
        // Planner adds an entry at league start with the league cleared,
        // so the widget never shows a past event between app launches.
        let plan = WidgetTimelinePlanner.plan(snapshot: store.load(), now: Date())
        let entries = plan.entries.map { WidgetEntry(date: $0.date, snapshot: $0.snapshot) }
        completion(Timeline(entries: entries, policy: .after(plan.refreshAfter)))
    }
}

struct PokeTrainerLabWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(String(localized: "widget.title"), systemImage: "square.stack.3d.up")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if let snapshot = entry.snapshot, snapshot.deckName != nil || snapshot.hasRecord || snapshot.hasLeague {
                deckContent(snapshot)
            } else {
                Text(String(localized: "widget.empty"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.background, for: .widget)
    }

    @ViewBuilder
    private func deckContent(_ snapshot: WidgetSnapshot) -> some View {
        if let deckName = snapshot.deckName {
            Text(deckName)
                .font(.headline)
                .lineLimit(2)
        }
        if let record = snapshot.recordText {
            HStack(spacing: 4) {
                Text(String(localized: "widget.record"))
                    .foregroundStyle(.secondary)
                Text(verbatim: record)
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            .font(.subheadline)
        }
        if family != .systemSmall || (snapshot.deckName == nil && !snapshot.hasRecord),
           let leagueName = snapshot.nextLeagueName,
           let leagueDate = snapshot.nextLeagueDate {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "widget.next_league"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(verbatim: "\(leagueName) · \(leagueDate.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption.weight(.medium))
                    .lineLimit(2)
            }
        }
    }
}

struct PokeTrainerLabWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PokeTrainerLabWidget", provider: WidgetTimelineProvider()) { entry in
            PokeTrainerLabWidgetView(entry: entry)
        }
        .configurationDisplayName(String(localized: "widget.title"))
        .description(String(localized: "widget.description"))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TournamentLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TournamentLiveActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 4) {
                Text(context.attributes.eventTitle)
                    .font(.headline)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    if let deckName = context.state.deckName {
                        Text(deckName).lineLimit(1)
                    }
                    Text(verbatim: context.state.recordText)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                    Text(context.state.phase)
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .activityBackgroundTint(.clear)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.attributes.eventTitle).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(verbatim: context.state.recordText)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.phase)
                        .foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: "trophy")
            } compactTrailing: {
                Text(verbatim: context.state.recordText)
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "trophy")
            }
        }
    }
}

@main
struct PokeTrainerLabWidgetBundle: WidgetBundle {
    var body: some Widget {
        PokeTrainerLabWidget()
        TournamentLiveActivityWidget()
    }
}

#Preview(as: .systemMedium) {
    PokeTrainerLabWidget()
} timeline: {
    WidgetEntry(
        date: Date(timeIntervalSince1970: 1_767_225_600),
        snapshot: WidgetSnapshot(
            deckName: "Dragapult ex",
            wins: 13,
            losses: 8,
            ties: 1,
            nextLeagueName: "League Cup",
            nextLeagueDate: Date(timeIntervalSince1970: 1_767_830_400),
            generatedAt: Date(timeIntervalSince1970: 1_767_225_600)
        )
    )
    WidgetEntry(date: Date(timeIntervalSince1970: 1_767_225_600), snapshot: nil)
}
