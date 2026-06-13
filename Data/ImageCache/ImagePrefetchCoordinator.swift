import Foundation

final class ImagePrefetchCoordinator: ObservableObject {
    @Published private(set) var progress: ImagePrefetchProgress?

    @MainActor
    func update(_ progress: ImagePrefetchProgress?) {
        self.progress = progress
    }
}
