import CloudKit
import PokeTrainerLabData
import PokeTrainerLabDomain
import UIKit

@MainActor
final class UserDataPushAppDelegate: NSObject, UIApplicationDelegate {
    private var engine: (any UserDataSyncEngine)?
    private var registrationRequested = false
    private var registered = false
    private var installingSubscription = false
    private var subscriptionInstalled = false
    private let logger = ConsoleAppLogger()

    func configure(engine: any UserDataSyncEngine) {
        self.engine = engine
        Task {
            guard await engine.isEnabled() else { return }
            if !registrationRequested {
                registrationRequested = true
                UIApplication.shared.registerForRemoteNotifications()
            } else if registered {
                await installSubscription()
            }
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        registered = true
        Task { await installSubscription() }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        logger.warning("iCloud push unavailable; foreground incremental checks remain active: \(error)")
    }

    private func installSubscription() async {
        guard registered, !installingSubscription, !subscriptionInstalled,
              let engine = engine as? UserDataSyncEngineImpl,
              await engine.isEnabled(), case .idle(let date) = await engine.status(), date != nil else { return }
        installingSubscription = true
        defer { installingSubscription = false }
        do {
            try await engine.preparePushSubscription()
            subscriptionInstalled = true
        } catch { logger.warning("iCloud subscription registration failed: \(error)") }
    }

    /// A fast app switch must not strand the last committed edit behind
    /// the foreground debounce. iOS still controls the execution budget.
    func flushBeforeSuspension() {
        guard let engine else { return }
        var identifier = UIBackgroundTaskIdentifier.invalid
        let finish: @MainActor () -> Void = {
            guard identifier != .invalid else { return }
            UIApplication.shared.endBackgroundTask(identifier)
            identifier = .invalid
        }
        identifier = UIApplication.shared.beginBackgroundTask(withName: "User data sync", expirationHandler: finish)
        guard identifier != .invalid else { return }
        Task {
            defer { finish() }
            guard await engine.isEnabled() else { return }
            _ = await engine.syncNow()
        }
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        guard CloudKitUserDataSyncProvider.isChangeNotification(userInfo),
              let engine, await engine.isEnabled() else { return .noData }
        if application.applicationState == .active {
            NotificationCenter.default.post(name: .userDataRemoteHint, object: nil)
            return .noData
        }
        switch await engine.syncNow() {
        case .idle: return .newData
        case .failed, .unavailable: return .failed
        default: return .noData
        }
    }
}
