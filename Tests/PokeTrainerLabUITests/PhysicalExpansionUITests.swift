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
        let counter = app.staticTexts["cardLens.pageCounter"]
        XCTAssertTrue(counter.waitForExistence(timeout: 10))
        XCTAssertEqual(counter.label, "1 / 15")
        let artwork = app.buttons["cardLens.artwork"]
        XCTAssertTrue(artwork.waitForExistence(timeout: 10))
        artwork.swipeLeft()
        let nextPage = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "2 / 15"), object: counter)
        XCTAssertEqual(XCTWaiter.wait(for: [nextPage], timeout: 20), .completed)
        let previous = app.buttons["cardLens.previousCard"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true AND hittable == true"), object: previous)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        previous.tap()
        let firstPage = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "1 / 15"), object: counter)
        XCTAssertEqual(XCTWaiter.wait(for: [firstPage], timeout: 20), .completed)
        XCTAssertTrue(app.navigationBars["Charizard"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(set.waitForExistence(timeout: 20))
        XCTAssertEqual(search.value as? String, "MCD24")
    }

    func testStructuralAuditWithFullCatalogProducesExport() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        let profile = app.buttons["topbar.profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 45))
        profile.tap()
        let settings = app.descendants(matching: .any)["profile.settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let audit = app.descendants(matching: .any)["settings.catalogAudit"].firstMatch
        for _ in 0..<18 {
            if audit.exists && audit.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(audit.isHittable)
        audit.tap()
        let structural = app.buttons["Verifica dati locali"]
        XCTAssertTrue(structural.waitForExistence(timeout: 15))
        structural.tap()
        let export = app.buttons["Esporta rapporto JSON"]
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !export.exists {
            _ = export.waitForExistence(timeout: 3)
            if !export.exists { app.swipeUp() }
        }
        XCTAssertTrue(export.exists)
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = "Full catalog local audit export"
        evidence.lifetime = .keepAlways
        add(evidence)
    }

}
