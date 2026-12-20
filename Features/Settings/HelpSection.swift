import SwiftUI
import PokeTrainerLabDesignSystem

/// One in-app guide/FAQ topic. Typed data only; text lives in L10n with
/// all 6 languages (IT/EN are the authored source, DE/FR/ES/PT translated
/// in the same round — no silent fallback).
struct HelpTopic: Identifiable {
    let id: String
    let title: String
    let body: String
    let systemImage: String

    static var all: [HelpTopic] {
        [
            HelpTopic(id: "start", title: L10n.Help.startTitle, body: L10n.Help.startBody, systemImage: "square.stack.3d.up"),
            HelpTopic(id: "collection", title: L10n.Help.collectionTitle, body: L10n.Help.collectionBody, systemImage: "rectangle.stack"),
            HelpTopic(id: "decks", title: L10n.Help.decksTitle, body: L10n.Help.decksBody, systemImage: "square.stack.3d.up.fill"),
            HelpTopic(id: "matches", title: L10n.Help.matchesTitle, body: L10n.Help.matchesBody, systemImage: "chart.bar"),
            HelpTopic(id: "pokedex", title: L10n.Help.pokedexTitle, body: L10n.Help.pokedexBody, systemImage: "book.closed"),
            HelpTopic(id: "tournaments", title: L10n.Help.tournamentsTitle, body: L10n.Help.tournamentsBody, systemImage: "trophy"),
            HelpTopic(id: "backup", title: L10n.Help.backupTitle, body: L10n.Help.backupBody, systemImage: "icloud"),
            HelpTopic(id: "ai", title: L10n.Help.aiTitle, body: L10n.Help.aiBody, systemImage: "sparkles"),
            HelpTopic(
                id: "changelog", title: L10n.Help.changelogTitle,
                body: L10n.Help.changelogBody, systemImage: "sparkles.rectangle.stack"
            )
        ]
    }
}

/// Settings guide: how the main flows work, honest limits included,
/// readable offline with no external page.
struct HelpSection: View {
    var body: some View {
        Section(L10n.Help.sectionTitle) {
            ForEach(HelpTopic.all) { topic in
                NavigationLink {
                    HelpTopicView(topic: topic)
                } label: {
                    Label(topic.title, systemImage: topic.systemImage)
                }
            }
        }
    }
}

private struct HelpTopicView: View {
    @Environment(\.appTheme) private var appTheme
    let topic: HelpTopic

    var body: some View {
        ScrollView {
            Text(topic.body)
                .font(.body)
                .foregroundStyle(appTheme.palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(PTLSpacing.md)
        }
        .background(appTheme.palette.background)
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        List {
            HelpSection()
        }
    }
}
