import XCTest

final class MacWorkspaceUITests: XCTestCase {
    func testNativeCatalogOpensAndShowsExactCardInInspector() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let set = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac.home.set.")).firstMatch
        XCTAssertTrue(set.waitForExistence(timeout: 120), "Catalog home did not become ready")
        set.click()
        let count = app.descendants(matching: .any)["mac.catalog.count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 30))
        let firstCard = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac.card.")).firstMatch
        XCTAssertTrue(firstCard.waitForExistence(timeout: 30))
        XCTAssertFalse(app.descendants(matching: .any)["mac.inspector.close"].exists)
        firstCard.click()
        let name = app.descendants(matching: .any)["mac.inspector.cardName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        let label = name.label
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Native macOS catalog and card inspector"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.buttons["Apri dettaglio completo"].firstMatch.click()
        XCTAssertTrue(app.buttons["Indietro"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts[label].firstMatch.exists)
        let detail = XCTAttachment(screenshot: app.screenshot())
        detail.name = "Full card detail"
        detail.lifetime = .keepAlways
        add(detail)
        app.buttons["Indietro"].firstMatch.click()
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        XCTAssertEqual(name.label, label)
        app.descendants(matching: .any)["mac.inspector.close"].firstMatch.click()
        XCTAssertFalse(name.exists)
        XCTAssertTrue(firstCard.exists)
    }
}
