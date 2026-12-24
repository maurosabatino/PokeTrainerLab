import Foundation

/// App Group shared storage for `WidgetSnapshot`.
///
/// The group identifier is declared in both entitlements files
/// (`Resources/PokeTrainerLab.entitlements` and
/// `Widget/PokeTrainerLabWidget.entitlements`). It must also be registered
/// for both App IDs in the Apple Developer portal and verified on a Mac /
/// device with real signing: until then `UserDefaults(suiteName:)` may
/// return `nil` or an isolated suite, and the widget simply shows its
/// empty state instead of crashing.
struct WidgetSnapshotStore: Sendable {
    static let appGroupIdentifier = "group.com.maurosabatino.poketrainerlab"
    static let defaultsKey = "widget.snapshot.v1"

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = UserDefaults(suiteName: WidgetSnapshotStore.appGroupIdentifier)) {
        self.defaults = defaults
    }

    func save(_ snapshot: WidgetSnapshot) {
        guard let defaults else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }

    func load() -> WidgetSnapshot? {
        guard let data = defaults?.data(forKey: Self.defaultsKey) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data),
              snapshot.version == WidgetSnapshot.currentVersion else {
            return nil
        }
        return snapshot
    }
}
