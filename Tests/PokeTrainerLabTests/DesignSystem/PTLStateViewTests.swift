import Foundation
import Testing
import PokeTrainerLabDesignSystem
@testable import PokeTrainerLab

@Suite(.serialized)
final class PTLStateViewTests {
    @Test
    func test_defaultSystemImagePerKind() {
        #expect((PTLStateContent.defaultSystemImage(for: .empty)) == "tray")
        #expect((PTLStateContent.defaultSystemImage(for: .error)) == "wifi.exclamationmark")
        #expect((PTLStateContent.defaultSystemImage(for: .loading)) == "hourglass")
        #expect((PTLStateContent.defaultSystemImage(for: .noResults)) == "magnifyingglass")
    }

    @Test
    func test_explicitSystemImageAndActionAreKept() {
        let content = PTLStateContent(
            kind: .error,
            title: "Error",
            message: "Detail",
            systemImage: "exclamationmark.triangle.fill",
            actionTitle: "Retry"
        )
        #expect((content.systemImage) == "exclamationmark.triangle.fill")
        #expect((content.actionTitle) == "Retry")
        #expect((content.message) == "Detail")
    }
}
