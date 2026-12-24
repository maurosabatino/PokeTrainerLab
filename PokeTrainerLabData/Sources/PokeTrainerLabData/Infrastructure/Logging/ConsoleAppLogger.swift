import Foundation
import os
import PokeTrainerLabDomain

/// `os.Logger` sink for `AppLogger`. Messages are logged with
/// `.private` privacy: call sites interpolate ids, counts, error
/// values and occasionally user-derived labels, and none of that
/// belongs in a sysdiagnose/console capture in clear text. The
/// message is still fully visible to a debugger attached to the
/// running process, which is where these logs are actually read.
public final class ConsoleAppLogger: AppLogger {
    private let logger: Logger

    public init(
        subsystem: String = Bundle.main.bundleIdentifier ?? "PokeTrainerLab",
        category: String = "App"
    ) {
        logger = Logger(subsystem: subsystem, category: category)
    }

    public func debug(_ message: String) {
        logger.debug("\(message, privacy: .private)")
    }

    public func info(_ message: String) {
        logger.info("\(message, privacy: .private)")
    }

    public func warning(_ message: String) {
        logger.warning("\(message, privacy: .private)")
    }

    public func error(_ message: String) {
        logger.error("\(message, privacy: .private)")
    }
}
