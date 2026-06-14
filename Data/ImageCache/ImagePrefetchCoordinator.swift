import Observation

@Observable
@MainActor
final class ImagePrefetchCoordinator {
    private(set) var progress: ImagePrefetchProgress?

    func update(_ progress: ImagePrefetchProgress?) {
        self.progress = progress
    }
}
