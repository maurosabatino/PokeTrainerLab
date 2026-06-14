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

    private func loadImage() async {
        guard let url else {
            phase = .empty
            return
        }

        guard let cache = imageCache else {
            await fetchAndUpdate(url: url, animated: true)
            return
        }

        if await cache.isCached(url: url) {
            do {
                let uiImage = try await cache.image(for: url)
                phase = .success(Image(uiImage: uiImage))
            } catch {
                phase = .failure(error)
            }
        } else {
            phase = .empty
            do {
                let uiImage = try await cache.image(for: url)
                withAnimation(.easeIn(duration: 0.2)) {
                    phase = .success(Image(uiImage: uiImage))
                }
            } catch {
                phase = .failure(error)
            }
        }
    }

    private func fetchAndUpdate(url: URL, animated: Bool) async {
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let uiImage = UIImage(data: data) else { return }
            if animated {
                withAnimation(.easeIn(duration: 0.2)) {
                    phase = .success(Image(uiImage: uiImage))
                }
            } else {
                phase = .success(Image(uiImage: uiImage))
            }
        } catch {
            phase = .failure(error)
        }
    }
}
