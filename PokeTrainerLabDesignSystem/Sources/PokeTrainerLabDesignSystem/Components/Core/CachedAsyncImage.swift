import SwiftUI
import UIKit

/// Image loading boundary so DesignSystem stays dependency-free: the app
/// injects its disk cache through the environment.
public protocol PTLImageLoading: Sendable {
    func image(for url: URL) async throws -> UIImage
}

public enum PTLImageLoadingError: Error {
    case invalidResponse
    case invalidImageData
}

private struct PTLImageLoaderKey: EnvironmentKey {
    static let defaultValue: (any PTLImageLoading)? = nil
}

public extension EnvironmentValues {
    var ptlImageLoader: (any PTLImageLoading)? {
        get { self[PTLImageLoaderKey.self] }
        set { self[PTLImageLoaderKey.self] = newValue }
    }
}

public struct CachedAsyncImage<Content: View>: View {
    public let url: URL?

    public init(url: URL?, @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.url = url
        self.content = content
    }
    @ViewBuilder let content: (AsyncImagePhase) -> Content

    @Environment(\.ptlImageLoader) private var imageCache
    @State private var phase: AsyncImagePhase = .empty

    public var body: some View {
        content(phase)
            .task(id: url) {
                await loadImage()
            }
    }

    @MainActor
    private func loadImage() async {
        phase = .empty
        guard let url else { return }
        do {
            let uiImage: UIImage
            if let cache = imageCache {
                uiImage = try await cache.image(for: url)
            } else {
                let (data, response) = try await URLSession.shared.data(from: url)
                if let response = response as? HTTPURLResponse, !(200 ..< 300).contains(response.statusCode) {
                    throw PTLImageLoadingError.invalidResponse
                }
                guard let decoded = UIImage(data: data) else { throw PTLImageLoadingError.invalidImageData }
                uiImage = decoded
            }
            try Task.checkCancellation()
            phase = .success(Image(uiImage: uiImage))
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failure(error)
        }
    }
}
