import AppKit
import PokeTrainerLabData
import PokeTrainerLabDomain

@MainActor
final class MacUserDataPushDelegate: NSObject, NSApplicationDelegate {
    private let logger = ConsoleAppLogger()
    private var engine: UserDataSyncEngineImpl?
    private var registrationRequested = false
    private var registered = false
    private var installingSubscription = false
    private var subscriptionInstalled = false

    func configure(engine: UserDataSyncEngineImpl) {
        self.engine = engine
        Task {
            guard await engine.isEnabled() else { return }
            if !registrationRequested {
                registrationRequested = true
                NSApplication.shared.registerForRemoteNotifications()
            } else if registered {
                await installSubscription()
            }
        }
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        registered = true
        Task { await installSubscription() }
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        logger.warning("iCloud push unavailable; incremental checks remain active: \(error)")
    }

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        guard CloudKitUserDataSyncProvider.isChangeNotification(userInfo) else { return }
        NotificationCenter.default.post(name: .userDataRemoteHint, object: nil)
    }

    private func installSubscription() async {
        guard registered, !installingSubscription, !subscriptionInstalled,
              let engine, await engine.isEnabled(),
              case .idle(let date) = await engine.status(), date != nil else { return }
        installingSubscription = true
        defer { installingSubscription = false }
        do {
            try await engine.preparePushSubscription()
            subscriptionInstalled = true
        } catch {
            // Foreground metadata-only checks still work without push.
            logger.warning("CloudKit subscription could not be registered: \(error)")
        }
    }
}
