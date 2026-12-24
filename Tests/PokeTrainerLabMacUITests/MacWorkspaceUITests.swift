import XCTest

final class MacWorkspaceUITests: XCTestCase {
    func testNativeCatalogOpensAndShowsExactCardInInspector() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let count = app.descendants(matching: .any)["mac.catalog.count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 120), "Catalog did not become ready")
        let firstCard = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac.card.")).firstMatch
        XCTAssertTrue(firstCard.waitForExistence(timeout: 30))
        firstCard.click()
        XCTAssertTrue(app.descendants(matching: .any)["mac.inspector.cardName"].firstMatch.waitForExistence(timeout: 15))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Native macOS catalog and card inspector"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
