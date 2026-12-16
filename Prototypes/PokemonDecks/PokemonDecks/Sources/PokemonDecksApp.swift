import SwiftUI

@main
struct PokemonDecksApp: App {
    @State private var profileStore = ProfileStore()
    private let client = TCGDexClient()

    var body: some Scene {
        WindowGroup {
            AppShellView()
                .environment(profileStore)
                .environment(client)
        }
    }
}
