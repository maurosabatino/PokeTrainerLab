import SwiftUI

@main
struct PokeTrainerLabApp: App {
    private let dependencyContainer = AppDependencyContainer(
        environment: .remoteCached
    )

    var body: some Scene {
        WindowGroup {
            RootView(dependencyContainer: dependencyContainer)
        }
    }
}
