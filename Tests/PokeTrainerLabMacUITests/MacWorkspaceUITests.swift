import XCTest

final class MacWorkspaceUITests: XCTestCase {
    func testSidebarGroupTogglesFromTextAndWhitespace() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let home = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac.home.set.")).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 120))
        let international = app.buttons["mac.sidebar.group.language.it-IT"]
        let series = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac.sidebar.group.series.it-IT.")).firstMatch
        XCTAssertTrue(international.waitForExistence(timeout: 20))
        XCTAssertTrue(series.waitForExistence(timeout: 20))

        // Tap the label area, not the chevron. No catalogue selection should change.
        international.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.5)).click()
        XCTAssertTrue(series.waitForNonExistence(timeout: 10))
        XCTAssertTrue(home.exists)
        // The middle/empty part of the row is also an activation target.
        international.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5)).click()
        XCTAssertTrue(series.waitForExistence(timeout: 10))

        let set = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac.set.")).firstMatch
        series.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.5)).click()
        XCTAssertTrue(set.waitForExistence(timeout: 15))
        series.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5)).click()
        XCTAssertTrue(set.waitForNonExistence(timeout: 10))
        XCTAssertTrue(home.exists)

        let pocket = app.buttons["mac.sidebar.group.pocket"]
        let pocketSeries = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac.sidebar.group.pocket.series.")).firstMatch
        XCTAssertTrue(pocket.waitForExistence(timeout: 10))
        pocket.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.5)).click()
        XCTAssertTrue(pocketSeries.waitForExistence(timeout: 10))
        pocket.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5)).click()
        XCTAssertTrue(pocketSeries.waitForNonExistence(timeout: 10))
    }

    func testNativeCatalogOpensAndShowsExactCardInInspector() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let set = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac.home.set.")).firstMatch
        XCTAssertTrue(set.waitForExistence(timeout: 120), "Catalog home did not become ready")
        set.click()
        let count = app.descendants(matching: .any)["mac.catalog.count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 30))
        // A collapsed group hides its selected child, not the current workspace.
        let international = app.buttons["mac.sidebar.group.language.it-IT"]
        let series = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac.sidebar.group.series.it-IT.")).firstMatch
        XCTAssertTrue(series.waitForExistence(timeout: 10))
        international.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.5)).click()
        XCTAssertTrue(series.waitForNonExistence(timeout: 10))
        XCTAssertTrue(count.exists)
        international.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5)).click()
        XCTAssertTrue(series.waitForExistence(timeout: 10))
        XCTAssertTrue(count.exists)
        let firstCard = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mac.card.")).firstMatch
        XCTAssertTrue(firstCard.waitForExistence(timeout: 30))
        XCTAssertFalse(app.descendants(matching: .any)["mac.inspector.close"].exists)
        firstCard.click()
        let name = app.descendants(matching: .any)["mac.inspector.cardName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        let label = name.label
        let printingID = String(firstCard.identifier.dropFirst("mac.card.".count))
        XCTAssertFalse(printingID.isEmpty)
        app.buttons["Apri dettaglio completo"].firstMatch.click()
        XCTAssertTrue(app.buttons["Indietro"].firstMatch.waitForExistence(timeout: 15))
        let fullName = app.descendants(matching: .any)["mac.detail.card.\(printingID)"].firstMatch
        XCTAssertTrue(fullName.waitForExistence(timeout: 15), "The full detail must show the identical printing")
        app.buttons["Indietro"].firstMatch.click()
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        XCTAssertEqual(name.label, label)
        app.descendants(matching: .any)["mac.inspector.close"].firstMatch.click()
        XCTAssertFalse(name.exists)
        XCTAssertTrue(firstCard.exists)
    }
}
