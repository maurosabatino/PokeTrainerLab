import SwiftUI

enum AppTab: Hashable {
    case decks
    case cards
    case profile
}

struct AppShellView: View {
    @State private var selectedTab: AppTab = .decks

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                DeckListView()
            }
            .tabItem { Label("Mazzi", systemImage: "rectangle.stack.fill") }
            .tag(AppTab.decks)

            NavigationStack {
                CardBrowserView()
            }
            .tabItem { Label("Carte", systemImage: "magnifyingglass") }
            .tag(AppTab.cards)

            NavigationStack {
                ProfileView()
            }
            .tabItem { Label("Profilo", systemImage: "person.crop.circle.fill") }
            .tag(AppTab.profile)
        }
    }
}
