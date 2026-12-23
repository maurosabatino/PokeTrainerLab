import XCTest

final class PhysicalExpansionUITests: XCTestCase {
    func testMcDonaldsArtworkOrderAndNativeDetailBack() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        let expansions = app.tabBars.buttons["Espansioni"]
        XCTAssertTrue(expansions.waitForExistence(timeout: 45))
        expansions.tap()
        let international = app.buttons["Internazionale"]
        if international.exists && !international.isSelected { international.tap() }
        let search = app.textFields["expansions.catalog.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText("MCD24")
        let set = app.buttons["expansions.set.2024sv.it-IT"]
        XCTAssertTrue(set.waitForExistence(timeout: 20))
        set.tap()
        let first = app.descendants(matching: .any)["expansion.card.2024sv-1_it-IT"].firstMatch
        let second = app.descendants(matching: .any)["expansion.card.2024sv-2_it-IT"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(first.frame.minX, second.frame.minX)
        XCTAssertLessThanOrEqual(first.frame.minY, second.frame.minY)
        let grid = XCTAttachment(screenshot: app.screenshot()); grid.name = "MCD24 grid"; grid.lifetime = .keepAlways; add(grid)
        first.tap()
        XCTAssertTrue(app.navigationBars["Charizard"].waitForExistence(timeout: 20))
        let detail = XCTAttachment(screenshot: app.screenshot()); detail.name = "MCD24 native detail"; detail.lifetime = .keepAlways; add(detail)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(set.waitForExistence(timeout: 20))
        XCTAssertEqual(search.value as? String, "MCD24")
    }
}
