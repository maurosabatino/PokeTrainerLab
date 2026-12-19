import Foundation
import PokeTrainerLabDomain

/// Which images bulk work may download without the person looking at them.
///
/// Default (Mauro, 2026-12-19): card *data* for every set plus each set's
/// logo/symbol are the priority. Card artwork is never bulk-downloaded by
/// default: it loads on demand for visible cards (`CachedAsyncImage`), is
/// prefetched only for the set currently open in `ExpansionView`, and joins
/// the offline pipeline only for sets the person explicitly opted in, one
/// set at a time. A legacy offline request therefore resumes as
/// data + branding only; it never restarts a mass artwork download.
struct ImageDownloadPolicy: Equatable, Sendable {
    /// Set keys (`language|code`) whose card artwork may be downloaded in bulk.
    let cardImageOptInSetKeys: Set<String>

    static let dataAndBrandingOnly = ImageDownloadPolicy(cardImageOptInSetKeys: [])

    func includesCardImages(for set: CardSet) -> Bool {
        cardImageOptInSetKeys.contains(Self.setKey(for: set))
    }

    static func setKey(for set: CardSet) -> String {
        "\(set.language.identifier)|\(set.code)"
    }

    /// Localised logo, English logo, symbol, PNG variants for
    /// incomplete branding, then the parent set's chain for subsets
    /// (see `CardSet.brandingURLCandidates`). This is one fallback
    /// chain, not a download list: prefetch and cells walk it until
    /// the first candidate loads and the pipeline remembers that
    /// winner, so dead candidates are not re-requested on every
    /// pass. The full list still serves cache accounting, where any
    /// candidate's bytes count as branding.
    static func brandingURLs(for set: CardSet) -> [URL] {
        set.brandingURLCandidates
    }

    /// Rough planning estimate shown before opting a set in. Real artwork
    /// varies by era/foil; the cache cap (512 MiB LRU) still applies, so an
    /// opted-in set can be evicted under pressure and re-downloaded on view.
    static let estimatedBytesPerCardImage: Int64 = 180_000

    static func estimatedCardImageBytes(cardCount: Int) -> Int64 {
        Int64(max(0, cardCount)) * estimatedBytesPerCardImage
    }
}
