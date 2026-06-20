import Foundation
import os
import PokeTrainerLabDomain

public final class ConsoleAppLogger: AppLogger {
    private let logger: Logger

    public init(
        subsystem: String = Bundle.main.bundleIdentifier ?? "PokeTrainerLab",
        category: String = "App"
    ) {
        logger = Logger(subsystem: subsystem, category: category)
    }

    public func debug(_ message: String) {
        logger.debug("\(message, privacy: .public)")
    }

    public func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }

    public func warning(_ message: String) {
        logger.warning("\(message, privacy: .public)")
    }

    public func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
    }
}
