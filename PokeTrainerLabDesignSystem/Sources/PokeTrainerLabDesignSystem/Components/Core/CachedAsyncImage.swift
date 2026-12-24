import SwiftUI

/// Thin view over `PTLImagePipeline`: the call site declares intent
/// (candidate URLs in fallback order + display bucket, or a target
/// size), the pipeline owns the fallback chain, caching, downsampling
/// and cancellation. This view only maps the load onto
/// `AsyncImagePhase`. **Never use `AsyncImage` directly** — it
/// bypasses the disk cache.
public struct CachedAsyncImage<Content: View>: View {
    public let request: PTLImageRequest
    @ViewBuilder let content: (AsyncImagePhase) -> Content
    private let load: (@Sendable (any PTLImagePipeline, PTLImageRequest) async throws -> UIImage)?

    @Environment(\.ptlImagePipeline) private var pipeline
    @State private var phase: AsyncImagePhase = .empty

    /// Custom loading can resolve verified domain-specific fallback URLs lazily
    /// through the same pipeline (with the request’s display size and priority).
    public init(
        request: PTLImageRequest,
        load: (@Sendable (any PTLImagePipeline, PTLImageRequest) async throws -> UIImage)? = nil,
        @ViewBuilder content: @escaping (AsyncImagePhase) -> Content
    ) {
        self.request = request
        self.load = load
        self.content = content
    }

    /// Bucket defaults to `.thumbnail` so a call site that forgets it
    /// stays cheap in grids; detail and fullscreen surfaces opt into
    /// the larger buckets explicitly.
    public init(
        url: URL?,
        bucket: PTLImageDisplayBucket = .thumbnail,
        @ViewBuilder content: @escaping (AsyncImagePhase) -> Content
    ) {
        self.init(request: PTLImageRequest(url: url, bucket: bucket), content: content)
    }

    /// Fallback candidates tried in order by the pipeline when earlier
    /// ones fail (e.g. a missing localised set logo, then English,
    /// then symbol).
    public init(
        urls: [URL],
        bucket: PTLImageDisplayBucket = .thumbnail,
        @ViewBuilder content: @escaping (AsyncImagePhase) -> Content
    ) {
        self.init(request: PTLImageRequest(candidates: urls, bucket: bucket), content: content)
    }

    /// Target-size convenience: the bucket is derived from the size in
    /// points the image will occupy at the given display scale.
    public init(
        url: URL?,
        targetSize: CGSize,
        scale: CGFloat = 3,
        @ViewBuilder content: @escaping (AsyncImagePhase) -> Content
    ) {
        self.init(
            request: PTLImageRequest(url: url, targetSize: targetSize, scale: scale),
            content: content
        )
    }

    public var body: some View {
        content(phase)
            .task(id: request) {
                await loadImage()
            }
    }

    @MainActor
    private func loadImage() async {
        phase = .empty
        guard load != nil || !request.candidates.isEmpty else { return }
        do {
            let uiImage: UIImage
            if let load {
                uiImage = try await load(pipeline, request)
            } else {
                uiImage = try await pipeline.image(for: request)
            }
            try Task.checkCancellation()
            phase = .success(Image(uiImage: uiImage))
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            phase = .failure(error)
        }
    }
}
