import XCTest

/// Run only on a catalog-populated QA simulator; the imported deck is
/// intentionally a named QA fixture, not a modification to any existing deck.
final class DeckBuilderFlowUITests: XCTestCase {
    func testImportedDeckDraftReplacementCancelAndSave() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        let decks = app.buttons["Mazzi"].firstMatch
        XCTAssertTrue(decks.waitForExistence(timeout: 45))
        decks.tap()
        app.buttons["toolbar.overflow"].tap()
        let menuImport = app.buttons["decks.import.open"]
        let importAction = menuImport.exists ? menuImport : app.buttons["Importa"].firstMatch
        XCTAssertTrue(importAction.waitForExistence(timeout: 10))
        importAction.tap()
        let name = app.textFields["decks.import.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        let fixtureName = "!QA Deck Builder \(Int.max - Int(Date().timeIntervalSince1970 * 1000))"
        name.tap()
        name.typeText(fixtureName)
        let editor = app.textViews["decks.import.text"]
        for _ in 0..<4 where !editor.isHittable { app.swipeUp() }
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
        editor.tap()
        editor.typeText("Pokémon: 1\n3 Munkidori SFA 72\nTotale carte: 3")
        let resolve = app.buttons["decks.import.resolve"]
        XCTAssertTrue(resolve.waitForExistence(timeout: 15))
        resolve.tap()
        let save = app.buttons["tournament.saveDeck"]
        XCTAssertTrue(save.waitForExistence(timeout: 35))
        save.tap()
        let open = app.buttons["decks.featured.open"]
        XCTAssertTrue(open.waitForExistence(timeout: 20))
        open.tap()
        XCTAssertTrue(app.navigationBars[fixtureName].waitForExistence(timeout: 20))
        let edit = app.buttons["decks.builder.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["decks.detail.addCard"].exists)
        edit.tap()
        let sourceID = "sv06.5-072_it-IT"
        let targetID = "sv06-095_it-IT__holo"
        func replace() {
            let swap = app.buttons["decks.builder.replace.\(sourceID)"]
            XCTAssertTrue(swap.waitForExistence(timeout: 20))
            swap.tap()
            let toggle = app.switches["decks.builder.replacement.ownedOnly"]
            XCTAssertTrue(toggle.waitForExistence(timeout: 10))
            XCTAssertEqual(toggle.value as? String, "1", "Owned-only should default on when free copies exist")
            // SwiftUI reports the whole row as its switch frame. Hit the control at the trailing edge.
            let control = toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
            control.tap()
            XCTAssertEqual(toggle.value as? String, "0")
            XCTAssertTrue(app.buttons["decks.builder.replacement.me02.5-099_it-IT"].waitForExistence(timeout: 10))
            control.tap()
            XCTAssertEqual(toggle.value as? String, "1")
            let target = app.buttons["decks.builder.replacement.\(targetID)"]
            for _ in 0..<4 where !target.isHittable { app.swipeUp() }
            XCTAssertTrue(target.waitForExistence(timeout: 20))
            target.tap()
            let replacementEvidence = XCTAttachment(screenshot: app.screenshot())
            replacementEvidence.name = "Owned exact printing and available copies"
            replacementEvidence.lifetime = .keepAlways
            add(replacementEvidence)
            let confirm = app.buttons["decks.builder.replacement.confirm"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 10))
            confirm.tap()
            XCTAssertTrue(app.buttons["decks.builder.finish"].waitForExistence(timeout: 20))
            XCTAssertTrue(app.buttons["decks.builder.replace.\(targetID)"].waitForExistence(timeout: 20))
            let total = app.descendants(matching: .any)["decks.builder.total"].firstMatch
            XCTAssertTrue(total.waitForExistence(timeout: 10))
            XCTAssertEqual(total.value as? String, "3 / 60")
        }
        replace()
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = "Deck Builder draft with replacement, same card total"
        evidence.lifetime = .keepAlways
        add(evidence)
        app.buttons["decks.builder.cancel"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 15))
        edit.tap()
        replace()
        app.buttons["decks.builder.finish"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["decks.detail.addCard"].exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(decks.waitForExistence(timeout: 45))
        decks.tap()
        XCTAssertTrue(open.waitForExistence(timeout: 20))
        open.tap()
        XCTAssertTrue(app.navigationBars[fixtureName].waitForExistence(timeout: 20))
        XCTAssertTrue(edit.waitForExistence(timeout: 20))
        edit.tap()
        XCTAssertTrue(app.buttons["decks.builder.replace.\(targetID)"].waitForExistence(timeout: 20))
        app.buttons["decks.builder.cancel"].tap()
    }
}
