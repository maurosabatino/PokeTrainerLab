import Foundation
import os

final class ConsoleAppLogger: AppLogger {
    private let logger: Logger

    init(
        subsystem: String = Bundle.main.bundleIdentifier ?? "PokeTrainerLab",
        category: String = "App"
    ) {
        logger = Logger(
            subsystem: subsystem,
            category: category
        )
    }

    func debug(_ message: String) {
        logger.debug("\(message, privacy: .public)")
    }

    func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }

    func warning(_ message: String) {
        logger.warning("\(message, privacy: .public)")
    }

    func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
    }
}
