# Image Pipeline

Read this when working on: image loading, prefetch, `CachedAsyncImage`, `PTLImagePipeline`, `ImagePipeline`.

All image work goes through one typed service. Call sites declare
intent only — candidate URLs in fallback order, a display bucket (or
target size), a priority — and the pipeline owns the fallback chain,
memory/disk caching, downsampling, download coalescing with
refcounted cancellation, prefetch and cache accounting. No view,
use case or settings screen touches cache internals.

## The boundary (DesignSystem, dependency-free)

`PokeTrainerLabDesignSystem/Sources/PokeTrainerLabDesignSystem/Components/Core/PTLImagePipeline.swift`

```swift
public struct PTLImageRequest {          // the one typed request
    let candidates: [URL]                // fallback order, deduplicated
    let bucket: PTLImageDisplayBucket    // rowThumbnail 256 / thumbnail 512 / detail 1024 / fullscreen 1600
    let priority: PTLImagePriority       // .visible / .prefetch
    // inits: (candidates:|url:, bucket:|targetSize:scale:, priority:)
    static func prefetch(url:) -> PTLImageRequest  // disk-only intent
}

public protocol PTLImagePipeline: Sendable {
    // Request-level API (extension — owns the candidate chain):
    func image(for request: PTLImageRequest) async throws -> UIImage
    func prefetch(_ request: PTLImageRequest) async -> Bool   // first reachable candidate
    func isCached(_ request: PTLImageRequest) async -> Bool   // any candidate
    // Candidate-level conformer surface (one URL, chain already chose it):
    func image(forCandidate:bucket:priority:) async throws -> UIImage
    func prefetchCandidate(_:priority:) async -> Bool         // disk-only, no decode
    func isCached(url:) async -> Bool
    func cachedURLs(among:) async -> Set<URL>                 // batch probe, one hop
    func usage() async -> PTLImageCacheUsage                  // totalBytes + fileCount
    func usageBytes(for urls: [URL]) async -> Int64
    func clearCache() async throws
    func enforceDiskCap() async
}
```

- Chain semantics: first candidate that loads wins; failures are
  never cached. Multi-candidate chains remember their winner
  (`ImageChainWinnerStore`, keyed by the exact ordered candidate list,
  TTL 30 days): the winner is tried first, forgotten only on a
  definitive failure, so dead prefixes are not re-requested every
  pass and a localized logo published later is rediscovered at TTL
  expiry. Cancellation stops the chain. Empty candidates throw
  `PTLImagePipelineError.noCandidates` (`prefetch` returns `false`).
- `prefetch(_:)` warms the first reachable candidate only; branding
  prefetch treats each set chain as one work unit (stop at first
  success, satisfied when any candidate is already on disk).
- Downloads pass through the shared `DownloadConcurrencyGate`
  (limit 6, interactive > standard > background); a visible request
  joining a queued prefetch download promotes it.
- `PTLImageDecoder` is the shared downsampling step (bucket cap
  while decoding) plus the header check for stored-but-not-decoded
  bytes.
- `PTLTransientImagePipeline` is the no-cache conformer
  (download + downsample, retains nothing, prefetch reports
  `false`). It is the SwiftUI environment default, so previews and
  the bundled environment render real artwork; the app injects the
  disk-backed pipeline at the root (`\.ptlImagePipeline`).

## The implementation (app target)

`Data/ImageCache/ImageDiskCache.swift` — `actor ImagePipeline: PTLImagePipeline`
(kept outside the SPM packages because it depends on UIKit and the
Domain signpost). Exactly one instance, owned by
`AppDependencyContainer.imagePipeline`; `nil` in `.bundled` or if
the caches directory cannot be resolved — bulk work is skipped then
and display uses `imagePipelineForDisplay` (transient fallback).
Never create a second instance: it would split the memory cache and
the in-flight download table while writing the same directory.

Storage path: `~/Library/Caches/<app>/ImageCache/` (built in
`AppDependencyContainer` from `FileManager`'s caches directory).
Cache key: SHA-256 of the URL string → hex filename (no extension),
original bytes shared by every bucket. The session uses a 15 s
request timeout / 30 s resource timeout by default.

**Memory cache:** decoded bitmaps keyed by bucket + URL
(`PTLImageDisplayBucket.cacheKey(for:)`), 48 MiB / 240 entries, so a
grid cell never evicts or is served the fullscreen bitmap.

**Disk cap / LRU (2026-12-15):** on-disk size is capped at
`maxDiskBytes` (default 512 MiB). After a write that crosses the
cap, least-recently-used files are evicted oldest-first; recency is
the file modification date, refreshed on every disk read (memory
hits do not touch the file). The just-written file is never evicted
by its own write, so a single image larger than the cap is kept. A
pre-existing over-cap cache shrinks at the first write, or
immediately via `enforceDiskCap()`. The actor indexes file sizes and
LRU links after one metadata scan, then updates them on writes and
disk hits; crossing the cap no longer traverses the directory for
each new image. An explicit usage read reconciles files purged by iOS.
Reading file size / timestamps
inside the app container is declared in
`Resources/PrivacyInfo.xcprivacy` (reason `C617.1`). `usage()` scans
the directory: call it when displaying the value, not per image.

**In-flight coalescing + refcounted cancellation:** concurrent
requests for the same URL share one download of the original bytes;
each waiter then decodes its own bucket. Waiters are refcounted:
one caller cancelling (cell scrolled away, prefetch Stop) only
drops its reference, and the download itself is cancelled when the
last waiter leaves, so fast scrolling no longer downloads every
cell it touches in competition with the visible ones.

**Prefetch is disk-only:** download, validate the image header,
write. No full decode and no memory-cache insertion, so background
prefetch never evicts visible cells or burns CPU on pixels nobody
is looking at yet. It joins the refcounted download, so it
coalesces with a visible cell asking for the same URL.

## CachedAsyncImage

`PokeTrainerLabDesignSystem/.../Components/Core/CachedAsyncImage.swift`
— a thin view: it builds one `PTLImageRequest` from the call site's
intent and maps the pipeline result onto `AsyncImagePhase`.

```swift
CachedAsyncImage(url: card.images.front, bucket: .detail) { phase in
    switch phase {
    case .success(let image): image.resizable()
    case .failure: Image("card_placeholder")
    case .empty: ProgressView()
    @unknown default: EmptyView()
    }
}
CachedAsyncImage(urls: cardSet.brandingURLCandidates, bucket: .thumbnail) { ... }
CachedAsyncImage(url: url, targetSize: size) { ... }  // bucket derived
```

Bucket defaults to `.thumbnail`; detail/fullscreen surfaces opt in
explicitly. **Never use `AsyncImage` directly** — it bypasses the
disk cache. No fallback logic in views: pass the whole candidate
chain (set branding, Pokédex artwork + representative card) as
`urls:` and let the pipeline walk it.

## ImagePrefetchUseCase / ImagePrefetchCoordinator

`ImagePrefetchUseCase` is created via
`AppDependencyContainer.makeImagePrefetchUseCase()` (returns `nil`
when there is no disk-backed pipeline) and talks to the pipeline
only through `PTLImagePipeline`. Callers pass a typed
`ImagePrefetchRequest` with a scope: `.setBranding` (logo/symbol
from the set model, bulk-safe) or `.cardImages` (front-image URLs
of persisted cards). It deduplicates in first-seen order
(deterministic resume), skips already-cached ones via one batch
`cachedURLs(among:)` probe, then prefetches in parallel (request
concurrency, clamped 1...8, `.background` priority via
`.prefetch(url:)` requests).

`ImagePrefetchCoordinator` is `@Observable` and bridges progress
updates from the use case to the UI. It is passed by reference to
`CollectionView` and exposed via
`imagePrefetchCoordinator.progress: ImagePrefetchProgress?`. Bulk
offline progress samples item callbacks at up to eight updates per
second before hopping to the main actor; start, phase transitions
and completion are independent of sampling.

Offline/Settings accounting goes through the same API:
`OfflineDownloadManager.refreshCacheStats()` reads `usage()` +
`usageBytes(for:)` (branding split) and `clearImageCache()` calls
`clearCache()`; `SettingsDependencies.imagePipeline` carries the
protocol, never the concrete cache.

**Scroll-window prefetch (slice J, 2026-12-20):** `ExpansionView`'s grid warms only the
`PTLImagePrefetchWindow` (18 items past the furthest materialised cell), debounced 250 ms with
cancellation as the anchor moves, max 2 concurrent, disk-only at `.prefetch` priority behind
visible work in the shared gate, cancelled on leaving. The anchor lives in a non-observed
reference box so cell appearance never invalidates the grid. Bucket choice follows the rendered
surface at 3x: `.rowThumbnail` (256) for list rows/sprites/blurred backdrops, `.thumbnail`
(512) for the 3-column mosaic, `.detail`/`.fullscreen` for single surfaces only.

**Policy (`Data/ImageCache/ImageDownloadPolicy.swift`, 2026-12-19):** card artwork is never bulk-downloaded by
default. The offline pipeline fetches card data + set logo/symbol; artwork loads on demand for visible cards,
is prefetched only in the bounded scroll window of the set open in `ExpansionView` (above), and joins the offline pipeline only for sets explicitly opted in one by one
(`OfflineDownloadState` per-set opt-in, absent key = none, so a legacy request never restarts a mass download).
Coordinate bulk progress display through `ImagePrefetchCoordinator` (opted-in card images only). Its result
distinguishes attempted/completed/failed transfers; cancellation stops adding work, URL duplicates are
eliminated, and cache-write errors remain failures. `usageBytes(for:)` splits Settings occupancy into
logos/symbols (known URLs, current card language) versus card artwork (the remainder). See `sync-pipeline.md`.

## Fullscreen shine layers (Malie TCGL)

The fullscreen card viewer (`CardDetailFullscreenSheet`) composites
holographic shine from two sources, resolved per printing by
`CardShineSource`:

1. **Real Malie layers first.** The formatted TCGL export at
   malie.io includes the foil and etching layers for foil/holo cards
   (six languages, SV era; SWSH was announced as planned, coverage
   is not complete for older eras). `MalieMapper` already maps them
   per card/variant into `CardImages.foil` / `CardImages.etch`
   (localized URL, English fallback). The viewer loads them through
   `CachedAsyncImage` bucket `.fullscreen` — same pipeline/cache as
   card artwork — masking tilt-shifted iridescence through the foil
   layer and compositing etching with tilt-linked opacity.
2. **Procedural fallback.** TCGDex provides no artwork/foil mask,
   so cards without Malie layers (TCGDex-sourced, uncovered eras)
   use differentiated procedural patterns by variant type
   (reverse frame, holo artwork window, cosmos, cracked ice,
   Poké/Master Ball, stamp seal, etched) with geometric masks —
   approximations, not pixel-perfect. Mapping lives in
   `CardShinePatternMapper` (variant slug + rarity + set era).

Malie asks projects using the data for a credits shout-out (not a
legal requirement); Settings → Legal → Credits carries it.

### Metal rendering (fullscreen only)

The same layers render through Metal stitchable shaders
(`CardHolographicShaders.metal`, glue in `CardHolographicMetal.swift`)
when a Metal device exists and Reduce Motion is off: iridescence
masked by the real Malie foil alpha (`colorEffect`), tilt-lit relief
from the etching layer (`layerEffect`, 2pt sample offset), and a
differentiated procedural pattern shader (reverse frame, holo
artwork, cosmos sparkle, cracked-ice voronoi, Poké/Master Ball,
stamp seal, etched lines) with deterministic hash sparkle when no
foil layer exists. Light band and hue phase follow the normalized
tilt. Performance contract: shaders run only on the single
fullscreen card, never in grids/cells; the 30fps timeline runs only
while the tilt is moving in the foreground and pauses when the card
is still or the scene leaves `.active`; Low Power Mode or serious
thermal pressure caps sparkle density and stops the timeline
(`.reduced`). Reduce Motion or no Metal device falls back to the
exact pre-Metal SwiftUI layer stack (`.legacy`). Policy and uniforms
are pure values in `CardFullscreenViewerModel.swift`
(`CardMetalShinePolicy`, `CardMetalShineUniforms`) with tests.


## Verified exceptions in the catalog

The Japanese coverage checks currently include MF (49/49), M5 (118/118),
M6 (113/113) and M6a (176/176). `VerifiedCatalogArtwork` preserves an
existing source URL, otherwise matches the exact Japanese set and printed
collector number. The main sources are the public Japanese card detail
pages and [M6a publisher gallery](https://www.30th.pokemon-card.com/product/m6a).
`151/103` and `152/103` render their respective halves of the publisher's
combined LEGEND artwork, with one source download and separate render
cache keys. The unpublished RGB prints use the exact static catalog
images from [Myca B](https://myca.dmm.com/pokemon-trading-card-game/items/single-card/374885),
[Myca G](https://myca.dmm.com/pokemon-trading-card-game/items/single-card/374875)
and [Myca R](https://myca.dmm.com/pokemon-trading-card-game/items/single-card/374865)
as fallbacks, not bundled assets.

The Italian Totodile McDonald's printings `2016xy-5` and `2021swsh-18`
do not yet have verified Italian images. When only an English TCGdex
path is available these two rows show a placeholder; an exact future
Italian URL can take its place without changing ownership or card IDs.

## Verified foil and etch layers

`MalieFinishArtwork` resolves a localized, aligned front/foil/etch from
the per-set `malie-finishes-*.json` resources. It never rewrites physical,
price, or ownership IDs. The manifest joins unambiguous English
set/number/family and exact provider finish metadata, then checks the
localized row uses that same TCGL physical issue. Unsupported overrides,
stamps, ambiguous parallels, and non-foil cards are not inferred.
Run `python3 scripts/generate-malie-finish-index.py` after refreshing the
reprint crosswalk. The generator stores URL references only.

Per-set manifests are lazily decoded off the UI actor and kept in a
bounded in-memory cache. Lente shows static masked light or relief;
fullscreen uses the existing Metal motion policy. Ordinary grid cells
keep their existing single image request; Poké Ball/Master Ball
thumbnails use a downsampled static preview. No layer draws over the
fallback TCGdex scan if the aligned front is absent.
