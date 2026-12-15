import SwiftUI
import UIKit

private struct ImageDiskCacheKey: EnvironmentKey {
    static let defaultValue: ImageDiskCache? = nil
}

extension EnvironmentValues {
    var imageDiskCache: ImageDiskCache? {
        get { self[ImageDiskCacheKey.self] }
        set { self[ImageDiskCacheKey.self] = newValue }
    }
}

struct CachedAsyncImage<Content: View>: View {
    let url: URL?
    @ViewBuilder let content: (AsyncImagePhase) -> Content

    @Environment(\.imageDiskCache) private var imageCache
    @State private var phase: AsyncImagePhase = .empty

    var body: some View {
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
                    throw ImageCacheError.invalidResponse
                }
                guard let decoded = UIImage(data: data) else { throw ImageCacheError.invalidImageData }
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
