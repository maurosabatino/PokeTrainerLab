import XCTest
import PokeTrainerLabDesignSystem
@testable import PokeTrainerLab

final class PTLStateViewTests: XCTestCase {
    func test_defaultSystemImagePerKind() {
        XCTAssertEqual(PTLStateContent.defaultSystemImage(for: .empty), "tray")
        XCTAssertEqual(PTLStateContent.defaultSystemImage(for: .error), "wifi.exclamationmark")
        XCTAssertEqual(PTLStateContent.defaultSystemImage(for: .loading), "hourglass")
        XCTAssertEqual(PTLStateContent.defaultSystemImage(for: .noResults), "magnifyingglass")
    }

    func test_explicitSystemImageAndActionAreKept() {
        let content = PTLStateContent(
            kind: .error,
            title: "Error",
            message: "Detail",
            systemImage: "exclamationmark.triangle.fill",
            actionTitle: "Retry"
        )
        XCTAssertEqual(content.systemImage, "exclamationmark.triangle.fill")
        XCTAssertEqual(content.actionTitle, "Retry")
        XCTAssertEqual(content.message, "Detail")
    }
}
