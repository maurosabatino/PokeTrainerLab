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
    private let imageOptInKey = "ptl.offline.cardImageOptInSets.v1"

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

    // MARK: - Card-image opt-in (per set, explicit only)

    /// Absent key (every install from before this policy, including a
    /// pending legacy offline request) means no set is opted in, so a
    /// resumed download fetches data + branding and never restarts the
    /// old mass artwork download.
    var imagePolicy: ImageDownloadPolicy {
        ImageDownloadPolicy(cardImageOptInSetKeys: Set(optedInImageSetKeys))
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
        preferences.set(Array(keys).sorted(), forKey: imageOptInKey)
    }

    private var optedInImageSetKeys: [String] {
        preferences.stringArray(forKey: imageOptInKey) ?? []
    }

    func reset() {
        pause(userInitiated: false)
        preferences.removeObject(forKey: checkpointsKey)
        preferences.removeObject(forKey: imageOptInKey)
    }

    private var checkpoints: [String: String] {
        preferences.dictionary(forKey: checkpointsKey) as? [String: String] ?? [:]
    }

    private func key(_ set: CardSet) -> String {
        "\(set.language.identifier)|\(set.code)"
    }

    private func signature(_ set: CardSet) -> String {
        // `mep` rows synced before the derived-image fallback carry no
        // artwork URL; bump only that set so it re-syncs once instead of
        // invalidating every checkpoint in the catalog.
        let marker = set.code == "mep" ? "variants2-images3" : "variants2"
        return "\(set.hash)|\(set.recordsCount)|\(set.totalCount)|\(marker)"
    }
}
