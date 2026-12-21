import Foundation
import PokeTrainerLabDomain

/// Separate from catalog readiness: interrupted offline work must remain resumable.
@MainActor
final class OfflineDownloadState {
    private let preferences: UserDefaults
    private let pausedKey = "ptl.offline.paused"
    private let enabledKey = "ptl.offline.requested"
    private let languageKey = "ptl.offline.language"
    private let checkpointsKey = "ptl.offline.completedSets.v1"
    private let brandingKey = "ptl.offline.brandingSets.v1"
    private let cardImageStatesKey = "ptl.offline.cardImageAttempts.v1"
    private let imageOptInKey = "ptl.offline.cardImageOptInSets.v1"

    /// A set whose logo/symbol chain has no reachable asset (several
    /// promo/old sets, Dominio Delta at last check) is retried at most
    /// this often, so a newly published asset is still picked up
    /// without a network round-trip on every launch.
    static let brandingFailureTTL: TimeInterval = 7 * 24 * 60 * 60

    static let cardImageFailureTTL: TimeInterval = 6 * 60 * 60

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
    }

    var isPaused: Bool {
        preferences.bool(forKey: pausedKey)
    }

    var isRequested: Bool {
        preferences.bool(forKey: enabledKey)
    }

    var language: CardLanguage? {
        preferences.string(forKey: languageKey).map(CardLanguage.init(identifier:))
    }

    func request(language: CardLanguage) {
        preferences.set(false, forKey: pausedKey)
        preferences.set(language.identifier, forKey: languageKey)
        preferences.set(true, forKey: enabledKey)
    }

    func pause(userInitiated: Bool = true) {
        preferences.set(false, forKey: enabledKey)
        preferences.set(userInitiated, forKey: pausedKey)
    }

    func hasCheckpoint(_ set: CardSet) -> Bool {
        checkpoints[key(set)] != nil
    }

    func isComplete(_ set: CardSet) -> Bool {
        checkpoints[key(set)] == signature(set)
    }

    func markComplete(_ set: CardSet) {
        var values = checkpoints
        values[key(set)] = signature(set)
        preferences.set(values, forKey: checkpointsKey)
    }

    // MARK: - Set branding (logo/symbol) completion

    /// Branding used to be rechecked against the disk cache on every
    /// pass, so each launch visibly recounted every set and retried
    /// the network for sets with no published asset. Completion is
    /// now persisted per set signature: success settles the set until
    /// its signature changes, failure settles it for
    /// `brandingFailureTTL`. Clearing the image cache clears these
    /// markers too, so no false completion survives an empty cache.
    func isBrandingSettled(_ set: CardSet, now: Date = Date()) -> Bool {
        isBrandingSettled(value: brandingStates[key(set)], for: set, now: now)
    }

    /// Indices of sets with nothing left to download, computed with a
    /// single read of each persisted dictionary instead of one
    /// UserDefaults round-trip per set on the launch path.
    func settledIndices(among sets: [CardSet], brandingRequired: Bool, now: Date = Date()) -> Set<Int> {
        let completed = checkpoints
        let branding = brandingStates
        let optedIn = Set(optedInImageSetKeys)
        let artwork = cardImageStates
        return Set(sets.indices.filter { index in
            let set = sets[index]
            let setKey = key(set)
            guard completed[setKey] == signature(set) else { return false }
            if brandingRequired, optedIn.contains(setKey),
               !isCardArtworkSettled(value: artwork[setKey], for: set, now: now) {
                return false
            }
            return !brandingRequired || isBrandingSettled(value: branding[key(set)], for: set, now: now)
        })
    }

    private func isBrandingSettled(value: String?, for set: CardSet, now: Date) -> Bool {
        guard let value else { return false }
        if value == "ok|\(signature(set))" {
            return true
        }
        let parts = value.split(separator: "|", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[0] == "fail", parts[2] == signature(set),
              let failedAt = TimeInterval(parts[1]) else { return false }
        return now.timeIntervalSince1970 - failedAt < Self.brandingFailureTTL
    }

    func markBrandingComplete(_ set: CardSet) {
        var values = brandingStates
        values[key(set)] = "ok|\(signature(set))"
        preferences.set(values, forKey: brandingKey)
    }

    func markBrandingFailed(_ set: CardSet, now: Date = Date()) {
        var values = brandingStates
        values[key(set)] = "fail|\(Int(now.timeIntervalSince1970))|\(signature(set))"
        preferences.set(values, forKey: brandingKey)
    }

    func clearBrandingState() {
        preferences.removeObject(forKey: brandingKey)
    }

    private var brandingStates: [String: String] {
        preferences.dictionary(forKey: brandingKey) as? [String: String] ?? [:]
    }

    // MARK: - Card-image opt-in (per set, explicit only)

    /// Absent key (every install from before this policy, including a
    /// pending legacy offline request) means no set is opted in, so a
    /// resumed download fetches data + branding and never restarts the
    /// old mass artwork download.
    var imagePolicy: ImageDownloadPolicy {
        ImageDownloadPolicy(cardImageOptInSetKeys: Set(optedInImageSetKeys))
    }

    func isCardArtworkSettled(_ set: CardSet, now: Date = Date()) -> Bool {
        isCardArtworkSettled(value: cardImageStates[key(set)], for: set, now: now)
    }

    func hasDeferredArtworkFailures(among sets: [CardSet], now: Date = Date()) -> Bool {
        let artwork = cardImageStates
        let optedIn = Set(optedInImageSetKeys)
        return sets.contains { set in
            let setKey = key(set)
            guard optedIn.contains(setKey), let value = artwork[setKey], value.hasPrefix("fail|") else { return false }
            return isCardArtworkSettled(value: value, for: set, now: now)
        }
    }

    private func isCardArtworkSettled(value: String?, for set: CardSet, now: Date) -> Bool {
        guard let value else { return false }
        let currentSignature = signature(set)
        if value == "ok|\(currentSignature)" { return true }
        let parts = value.split(separator: "|", maxSplits: 2)
        guard parts.count == 3, parts[0] == "fail", parts[2] == currentSignature,
              let failedAt = TimeInterval(parts[1]) else { return false }
        return now.timeIntervalSince1970 - failedAt < Self.cardImageFailureTTL
    }

    func recordCardArtworkAttempt(_ set: CardSet, succeeded: Bool, now: Date = Date()) {
        guard isCardImageOptedIn(set) else { return }
        let outcome = succeeded ? "ok" : "fail|\(Int(now.timeIntervalSince1970))"
        var attempts = cardImageStates
        attempts[key(set)] = "\(outcome)|\(signature(set))"
        preferences.set(attempts, forKey: cardImageStatesKey)
    }

    func clearCardArtworkState(for set: CardSet? = nil) {
        guard let set else {
            preferences.removeObject(forKey: cardImageStatesKey)
            return
        }
        var attempts = cardImageStates
        attempts.removeValue(forKey: key(set))
        preferences.set(attempts, forKey: cardImageStatesKey)
    }

    private var cardImageStates: [String: String] {
        preferences.dictionary(forKey: cardImageStatesKey) as? [String: String] ?? [:]
    }

    var optedInImageSetCount: Int {
        optedInImageSetKeys.count
    }

    func isCardImageOptedIn(_ set: CardSet) -> Bool {
        imagePolicy.includesCardImages(for: set)
    }

    func setCardImageOptIn(_ enabled: Bool, for set: CardSet) {
        var keys = Set(optedInImageSetKeys)
        if enabled {
            keys.insert(ImageDownloadPolicy.setKey(for: set))
        } else {
            keys.remove(ImageDownloadPolicy.setKey(for: set))
        }
        let wasOptedIn = isCardImageOptedIn(set)
        preferences.set(Array(keys).sorted(), forKey: imageOptInKey)
        if enabled != wasOptedIn {
            clearCardArtworkState(for: set)
        }
    }

    private var optedInImageSetKeys: [String] {
        preferences.stringArray(forKey: imageOptInKey) ?? []
    }

    func reset() {
        pause(userInitiated: false)
        preferences.removeObject(forKey: checkpointsKey)
        preferences.removeObject(forKey: brandingKey)
        preferences.removeObject(forKey: imageOptInKey)
        clearCardArtworkState()
    }

    private var checkpoints: [String: String] {
        preferences.dictionary(forKey: checkpointsKey) as? [String: String] ?? [:]
    }

    private func key(_ set: CardSet) -> String {
        "\(set.language.identifier)|\(set.code)"
    }

    private func signature(_ set: CardSet) -> String {
        // `variants3`: rows synced before the 30th Celebration variant
        // fix carry phantom Regular/Holo variants beside the real
        // stamped holo (master set read 156/333 instead of the real
        // variant count). Bumping the marker re-syncs each set once
        // so stale variant rows are replaced, not just re-counted.
        // `mep` additionally keeps its derived-image marker.
        let marker = set.code == "mep" ? "variants3-images3" : "variants3"
        return "\(set.hash)|\(set.recordsCount)|\(set.totalCount)|\(marker)"
    }
}
