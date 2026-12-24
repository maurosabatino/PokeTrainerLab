import Observation

@Observable
@MainActor
final class ImagePrefetchCoordinator {
    private(set) var progress: ImagePrefetchProgress?

    func update(_ progress: ImagePrefetchProgress?) {
        guard progress != self.progress else { return }
        self.progress = progress
    }
}
