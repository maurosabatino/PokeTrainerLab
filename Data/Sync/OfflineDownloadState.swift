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

    func reset() {
        pause(userInitiated: false)
        preferences.removeObject(forKey: checkpointsKey)
    }

    private var checkpoints: [String: String] {
        preferences.dictionary(forKey: checkpointsKey) as? [String: String] ?? [:]
    }

    private func key(_ set: CardSet) -> String {
        "\(set.language.identifier)|\(set.code)"
    }

    private func signature(_ set: CardSet) -> String {
        "\(set.hash)|\(set.recordsCount)|\(set.totalCount)"
    }
}
