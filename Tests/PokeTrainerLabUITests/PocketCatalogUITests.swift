import XCTest

final class PocketCatalogUITests: XCTestCase {
    func testLatestPocketSetAndReturnToPhysicalCatalog() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        let expansions = app.tabBars.buttons["Espansioni"]
        XCTAssertTrue(expansions.waitForExistence(timeout: 45))
        expansions.tap()
        let pocket = app.buttons["Pocket"]
        XCTAssertTrue(pocket.waitForExistence(timeout: 30))
        pocket.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pocket.series.C"].waitForExistence(timeout: 20))
        let category = app.buttons["pocket.set.C2"]
        XCTAssertTrue(category.waitForExistence(timeout: 30))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Pocket catalog"; screenshot.lifetime = .keepAlways; add(screenshot)
        category.tap()
        let first = app.buttons["pocket.card.C2-001"]
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        let grid = XCTAttachment(screenshot: app.screenshot())
        grid.name = "C2 grid"; grid.lifetime = .keepAlways; add(grid)
        first.tap()
        XCTAssertTrue(app.navigationBars["Oddish"].waitForExistence(timeout: 10))
        let detail = XCTAttachment(screenshot: app.screenshot())
        detail.name = "C2 detail"; detail.lifetime = .keepAlways; add(detail)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        let search = app.searchFields.firstMatch
        if !search.exists { app.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap(); search.typeText("132")
        XCTAssertTrue(app.buttons["pocket.card.C2-132"].waitForExistence(timeout: 15))
    }
}
