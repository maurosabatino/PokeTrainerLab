# Image Cache

Read this when working on: image loading, prefetch, `CachedAsyncImage`, `ImageDiskCache`.

## ImageDiskCache

```swift
actor ImageDiskCache {
    init(directory: URL, session: URLSession = .shared)

    func image(for url: URL) async throws -> UIImage  // fetch or download
    func prefetch(url: URL) async -> Bool              // download-only, returns success
    func isCached(url: URL) -> Bool                   // sync, safe to call from any actor
    var cachedCount: Int { get }                       // number of cached files
    func clearCache() throws                           // deletes all cached files
}
```

Storage path: `~/Library/Caches/<app>/ImageCache/` (built in `AppDependencyContainer` from `FileManager`'s caches directory).
Source: `Data/ImageCache/ImageDiskCache.swift` (kept outside the SPM packages because it depends on UIKit).
Cache key: SHA-256 of the URL string → hex filename (no extension).
The `session` param uses a 15 s request timeout / 30 s resource timeout by default.

**Rules:**
- Always access via `@Environment(\.imageDiskCache)` — it is injected into the SwiftUI environment in `PokeTrainerLabApp`.
- Never create a second `ImageDiskCache` instance; there is exactly one, owned by `AppDependencyContainer`.
- `imageDiskCache` is `nil` in the `.bundled` environment — guard before use.

## CachedAsyncImage

`DesignSystem/Components/Core/CachedAsyncImage.swift`

```swift
CachedAsyncImage(url: card.images.front) { phase in
    switch phase {
    case .success(let image): image.resizable()
    case .failure: Image("card_placeholder")
    case .empty: ProgressView()
    @unknown default: EmptyView()
    }
}
```

Reads `@Environment(\.imageDiskCache)`. If the cache exists and the image is on disk, it loads synchronously inside a `.task(id: url)`. Falls back to `URLSession.shared` if the cache is absent. **Never use `AsyncImage` directly** — it bypasses the disk cache.

## ImagePrefetchUseCase / ImagePrefetchCoordinator

`ImagePrefetchUseCase` is created via `AppDependencyContainer.makeImagePrefetchUseCase()` (returns `nil` when no cache). It loads all cards from each set, collects front-image URLs, skips already-cached ones, then downloads in parallel (max 6 concurrent tasks, `.background` priority).

`ImagePrefetchCoordinator` is `@Observable` and bridges progress updates from the use case to the UI. It is passed by reference to `CollectionView` and exposed via `imagePrefetchCoordinator.progress: ImagePrefetchProgress?`.

**Do not call `ImagePrefetchUseCase.execute` from feature ViewModels.** The app-owned offline pipeline invokes it
per set after card synchronization, including when iOS grants background execution. Coordinate progress display
through `ImagePrefetchCoordinator`. Its result distinguishes attempted/completed/failed transfers; cancellation
stops adding work, URL duplicates are eliminated, and cache-write errors remain failures. See `sync-pipeline.md`.
