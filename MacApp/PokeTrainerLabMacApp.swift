import SwiftUI

@main
struct PokeTrainerLabMacApp: App {
    var body: some Scene {
        WindowGroup("Poké TrainerLab") {
            MacWorkspaceView()
                .frame(minWidth: 950, minHeight: 620)
        }
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
    }
}
