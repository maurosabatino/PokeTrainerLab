import Observation

@Observable
final class ImagePrefetchCoordinator {
    private(set) var progress: ImagePrefetchProgress?

    @MainActor
    func update(_ progress: ImagePrefetchProgress?) {
        self.progress = progress
    }
}
