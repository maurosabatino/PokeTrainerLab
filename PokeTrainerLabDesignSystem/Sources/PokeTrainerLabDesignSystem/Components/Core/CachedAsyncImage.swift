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
    /// Fallback candidates tried in order when earlier ones fail
    /// (e.g. a missing localised set logo, then English, then symbol).
    /// Failures are never cached, so a candidate that appears upstream
    /// later is picked up on the next appearance.
    public let fallbackURLs: [URL]

    public init(url: URL?, @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.url = url
        self.fallbackURLs = []
        self.content = content
    }

    public init(urls: [URL], @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.url = urls.first
        self.fallbackURLs = Array(urls.dropFirst())
        self.content = content
    }
    @ViewBuilder let content: (AsyncImagePhase) -> Content

    @Environment(\.ptlImageLoader) private var imageCache
    @State private var phase: AsyncImagePhase = .empty

    public var body: some View {
        content(phase)
            .task(id: [url].compactMap { $0 } + fallbackURLs) {
                await loadImage()
            }
    }

    @MainActor
    private func loadImage() async {
        phase = .empty
        let candidates = [url].compactMap { $0 } + fallbackURLs
        var lastError: Error = PTLImageLoadingError.invalidResponse
        for candidate in candidates {
            do {
                let uiImage = try await load(candidate)
                try Task.checkCancellation()
                phase = .success(Image(uiImage: uiImage))
                return
            } catch {
                if Task.isCancelled { return }
                lastError = error
            }
        }
        if !candidates.isEmpty {
            phase = .failure(lastError)
        }
    }

    private func load(_ url: URL) async throws -> UIImage {
        if let cache = imageCache {
            return try await cache.image(for: url)
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        if let response = response as? HTTPURLResponse, !(200 ..< 300).contains(response.statusCode) {
            throw PTLImageLoadingError.invalidResponse
        }
        guard let decoded = UIImage(data: data) else { throw PTLImageLoadingError.invalidImageData }
        return decoded
    }
}
