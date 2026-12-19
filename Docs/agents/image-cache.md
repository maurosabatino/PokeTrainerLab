# Image Cache

Read this when working on: image loading, prefetch, `CachedAsyncImage`, `ImageDiskCache`.

## ImageDiskCache

```swift
actor ImageDiskCache {
    init(directory: URL, maxDiskBytes: Int64 = 512 MiB, session: URLSession = ...)
    // default session: 15 s request / 30 s resource timeouts (see below)

    func image(for url: URL) async throws -> UIImage  // fetch or download
    func prefetch(url: URL) async -> Bool              // download-only, returns success
    func isCached(url: URL) -> Bool                   // sync, safe to call from any actor
    func cachedURLs(among urls: [URL]) -> Set<URL>    // batch probe, one actor hop
    var cachedCount: Int { get }                       // number of cached files
    var diskUsageBytes: Int64 { get }                  // bytes on disk (directory scan)
    func enforceDiskCap()                              // evict LRU until within cap
    func clearCache() throws                           // deletes all cached files
}
```

Storage path: `~/Library/Caches/<app>/ImageCache/` (built in `AppDependencyContainer` from `FileManager`'s caches directory).
Source: `Data/ImageCache/ImageDiskCache.swift` (kept outside the SPM packages because it depends on UIKit).
Cache key: SHA-256 of the URL string → hex filename (no extension).
The `session` param uses a 15 s request timeout / 30 s resource timeout by default.

**Disk cap / LRU (2026-12-15):** on-disk size is capped at `maxDiskBytes`
(default 512 MiB). After a write that crosses the cap, least-recently-used
files are evicted oldest-first; recency is the file modification date,
refreshed on every disk read (memory hits do not touch the file). The
just-written file is never evicted by its own write, so a single image
larger than the cap is kept. A pre-existing over-cap cache shrinks at the
first write, or immediately via `enforceDiskCap()`. Reading file size /
timestamps inside the app container is declared in
`Resources/PrivacyInfo.xcprivacy` (reason `C617.1`). `diskUsageBytes`
scans the directory: call it when displaying the value, not per image.

**In-flight coalescing:** concurrent `image(for:)` calls for the same URL
share one download. The shared task is unstructured, so one caller
cancelling (cell scrolled away, prefetch Stop) does not cancel it for the
others; a stopped prefetch therefore finishes its current window (max 6)
and warms the cache instead of aborting mid-download.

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

`ImagePrefetchUseCase` is created via `AppDependencyContainer.makeImagePrefetchUseCase()` (returns `nil` when no cache). Callers pass a typed `ImagePrefetchRequest` with a scope: `.setBranding` (logo/symbol from the set model, bulk-safe) or `.cardImages` (front-image URLs of persisted cards). It deduplicates in first-seen order (deterministic resume), skips already-cached ones via one batch `cachedURLs(among:)` probe, then downloads in parallel (request concurrency, clamped 1...8, `.background` priority).

`ImagePrefetchCoordinator` is `@Observable` and bridges progress updates from the use case to the UI. It is passed by reference to `CollectionView` and exposed via `imagePrefetchCoordinator.progress: ImagePrefetchProgress?`.

**Policy (`Data/ImageCache/ImageDownloadPolicy.swift`, 2026-12-19):** card artwork is never bulk-downloaded by
default. The offline pipeline fetches card data + set logo/symbol; artwork loads on demand for visible cards,
is prefetched only for the set open in `ExpansionView` (its ViewModel, max 4 concurrent, `.task` cancellation
on leaving), and joins the offline pipeline only for sets explicitly opted in one by one
(`OfflineDownloadState` per-set opt-in, absent key = none, so a legacy request never restarts a mass download).
Coordinate bulk progress display through `ImagePrefetchCoordinator` (opted-in card images only). Its result
distinguishes attempted/completed/failed transfers; cancellation stops adding work, URL duplicates are
eliminated, and cache-write errors remain failures. `usageBytes(for:)` splits Settings occupancy into
logos/symbols (known URLs, current card language) versus card artwork (the remainder). See `sync-pipeline.md`.
