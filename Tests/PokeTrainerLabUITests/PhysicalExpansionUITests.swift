import XCTest
import UIKit

final class PhysicalExpansionUITests: XCTestCase {
    func testJapaneseSetBrandingCatalog() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        let expansions = app.tabBars.buttons["Espansioni"]
        XCTAssertTrue(expansions.waitForExistence(timeout: 45))
        expansions.tap()
        let japanese = app.buttons["Giapponese"]
        XCTAssertTrue(japanese.waitForExistence(timeout: 25))
        japanese.tap()
        let anniversary = app.buttons["expansions.set.M6a.ja-JP"]
        XCTAssertTrue(anniversary.waitForExistence(timeout: 30))
        // Network artwork is an asynchronous visual surface. Capture its settled
        // state so the actual logos can be reviewed, not only the row labels.
        Thread.sleep(forTimeInterval: 4)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Japanese expansion wordmarks"
        shot.lifetime = .keepAlways
        add(shot)
        anniversary.tap()
        XCTAssertTrue(app.descendants(matching: .any)["expansion.card.M6a-001_ja-JP"].firstMatch.waitForExistence(timeout: 30))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(anniversary.waitForExistence(timeout: 15))
    }

    func testJapaneseTerastalGenericReverseIsPokeBallWithoutExtraVariant() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        let expansions = app.tabBars.buttons["Espansioni"]
        XCTAssertTrue(expansions.waitForExistence(timeout: 45))
        expansions.tap()
        let japanese = app.buttons["Giapponese"]
        XCTAssertTrue(japanese.waitForExistence(timeout: 25))
        japanese.tap()
        let search = app.textFields["expansions.catalog.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText("SV8a")
        let set = app.buttons["expansions.set.SV8a.ja-JP"]
        XCTAssertTrue(set.waitForExistence(timeout: 25))
        set.tap()
        let card = app.descendants(matching: .any)["expansion.card.SV8a-001_ja-JP"].firstMatch
        let identity = app.staticTexts["cardLens.identity"]
        if !identity.waitForExistence(timeout: 3) {
            XCTAssertTrue(card.waitForExistence(timeout: 35))
            card.tap()
        }
        let base = app.buttons["cardLens.printing.SV8a-001_ja-JP"]
        let pokeBall = app.buttons["cardLens.printing.SV8a-001_ja-JP__reverse"]
        let masterBall = app.buttons["cardLens.printing.SV8a-001_ja-JP__reverse+foil-masterball"]
        XCTAssertTrue(pokeBall.waitForExistence(timeout: 20))
        XCTAssertTrue(pokeBall.label.contains("Poké Ball"))
        XCTAssertTrue(masterBall.exists)
        XCTAssertTrue(masterBall.label.contains("Master Ball"))
        XCTAssertTrue(base.exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cardLens.printing.SV8a-001_ja-JP")).count, 3)
        app.scrollViews["cardLens.viewer"].swipeUp()
        XCTAssertTrue(pokeBall.isHittable)
        pokeBall.tap()
        XCTAssertTrue(pokeBall.isSelected)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Terastal Japanese Poké Ball corrected printing"
        shot.lifetime = .keepAlways; add(shot)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 15))
    }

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
        Thread.sleep(forTimeInterval: 3)
        let detail = XCTAttachment(screenshot: app.screenshot()); detail.name = "MCD24 artwork-derived native detail"; detail.lifetime = .keepAlways; add(detail)
        let counter = app.staticTexts["cardLens.pageCounter"]
        XCTAssertTrue(counter.waitForExistence(timeout: 10))
        XCTAssertEqual(counter.label, "1 / 15")
        let artwork = app.buttons["cardLens.artwork"]
        XCTAssertTrue(artwork.waitForExistence(timeout: 10))
        artwork.swipeLeft()
        let nextPage = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "2 / 15"), object: counter)
        XCTAssertEqual(XCTWaiter.wait(for: [nextPage], timeout: 20), .completed)
        XCTAssertFalse(app.descendants(matching: .any)["cardFullscreen.stock"].firstMatch.exists, "Paging must not present fullscreen")
        Thread.sleep(forTimeInterval: 3)
        let nextDetail = XCTAttachment(screenshot: app.screenshot())
        nextDetail.name = "MCD24 artwork-derived next card"; nextDetail.lifetime = .keepAlways; add(nextDetail)
        let previous = app.buttons["cardLens.previousCard"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true AND hittable == true"), object: previous)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        previous.tap()
        let firstPage = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "1 / 15"), object: counter)
        XCTAssertEqual(XCTWaiter.wait(for: [firstPage], timeout: 20), .completed)
        XCTAssertTrue(app.navigationBars["Charizard"].waitForExistence(timeout: 10))
        artwork.tap()
        let stock = app.descendants(matching: .any)["cardFullscreen.stock"].firstMatch
        XCTAssertTrue(stock.waitForExistence(timeout: 15))
        let fullscreen = XCTAttachment(screenshot: app.screenshot())
        fullscreen.name = "Artwork-derived fullscreen stage"; fullscreen.lifetime = .keepAlways; add(fullscreen)
        stock.swipeLeft()
        XCTAssertTrue(stock.exists, "Artwork drag must stay in fullscreen")
        app.buttons["xmark"].tap()
        XCTAssertTrue(counter.waitForExistence(timeout: 10))
        XCTAssertEqual(counter.label, "1 / 15")
        app.buttons["cardLens.sheet"].tap()
        let sheetArtwork = app.buttons["cardLens.sheetArtwork"]
        XCTAssertTrue(sheetArtwork.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["energy.symbol.fire"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["energy.symbol.water"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["energy.symbol.colorless"].firstMatch.exists)
        let before = XCTAttachment(screenshot: app.screenshot())
        before.name = "Sheet before fullscreen"; before.lifetime = .keepAlways; add(before)
        sheetArtwork.tap()
        XCTAssertTrue(stock.waitForExistence(timeout: 15))
        app.buttons["xmark"].tap()
        XCTAssertTrue(sheetArtwork.waitForExistence(timeout: 10))
        let after = XCTAttachment(screenshot: app.screenshot())
        after.name = "Sheet after fullscreen"; after.lifetime = .keepAlways; add(after)
        app.buttons["cardLens.closeSheet"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(set.waitForExistence(timeout: 20))
        XCTAssertEqual(search.value as? String, "MCD24")
    }

    func testPBLGridRecoversMissingLocalizedScans() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "me05", query: "PBL")
        let options = app.buttons["expansion.presentation.open"]
        XCTAssertTrue(options.waitForExistence(timeout: 20))
        options.tap()
        let grid = app.segmentedControls["expansion.presentation.layout"].buttons["Griglia"]
        XCTAssertTrue(grid.waitForExistence(timeout: 10))
        if !grid.isSelected { grid.tap() }
        let grayscale = app.switches["expansion.presentation.grayMissingArtwork"]
        XCTAssertTrue(grayscale.waitForExistence(timeout: 10))
        if !grayscale.isHittable { app.swipeUp() }
        let originalGrayscale = grayscale.value as? String
        if originalGrayscale == "1" { grayscale.tap() }
        app.buttons["expansion.presentation.done"].tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        for (index, number) in ["085", "089"].enumerated() {
            search.tap()
            if index > 0 { search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3)) }
            search.typeText(number)
            let card = app.buttons["expansion.card.me05-\(number)_it-IT"]
            XCTAssertTrue(card.waitForExistence(timeout: 20))
            var screenshot = app.screenshot()
            var colors = artworkColorCount(screenshot, card: card.frame, viewport: app.frame)
            let deadline = Date().addingTimeInterval(30)
            while colors < 20 && Date() < deadline {
                Thread.sleep(forTimeInterval: 1)
                screenshot = app.screenshot()
                colors = artworkColorCount(screenshot, card: card.frame, viewport: app.frame)
            }
            let evidence = XCTAttachment(screenshot: screenshot)
            evidence.name = "PBL \(number) recovered localized grid artwork"
            evidence.lifetime = .keepAlways
            add(evidence)
            // Top quarter of the known colourful illustration differs from the
            // featureless numeric placeholder; no production accessibility hook.
            XCTAssertGreaterThanOrEqual(colors, 20, "Expected the card scan, not its placeholder")
        }
        if originalGrayscale == "1" {
            options.tap()
            XCTAssertTrue(grayscale.waitForExistence(timeout: 10))
            if !grayscale.isHittable { app.swipeUp() }
            grayscale.tap()
            app.buttons["expansion.presentation.done"].tap()
        }
    }

    private func artworkColorCount(_ screenshot: XCUIScreenshot, card: CGRect, viewport: CGRect) -> Int {
        guard let full = screenshot.image.cgImage, viewport.width > 0, viewport.height > 0 else { return 0 }
        let xScale = CGFloat(full.width) / viewport.width
        let yScale = CGFloat(full.height) / viewport.height
        let region = CGRect(x: (card.minX + card.width * 0.1) * xScale,
                            y: (card.minY + card.height * 0.08) * yScale,
                            width: card.width * 0.8 * xScale, height: card.height * 0.2 * yScale).integral
        guard let crop = full.cropping(to: region) else { return 0 }
        var pixels = [UInt8](repeating: 0, count: 32 * 32 * 4)
        let rendered = pixels.withUnsafeMutableBytes { storage -> Bool in
            guard let context = CGContext(data: storage.baseAddress, width: 32, height: 32,
                                          bitsPerComponent: 8, bytesPerRow: 32 * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(crop, in: CGRect(x: 0, y: 0, width: 32, height: 32))
            return true
        }
        guard rendered else { return 0 }
        return Set(stride(from: 0, to: pixels.count, by: 4).map { offset in
            Int(pixels[offset] >> 4) * 256 + Int(pixels[offset + 1] >> 4) * 16 + Int(pixels[offset + 2] >> 4)
        }).count
    }

    func testExpansionFilterChipsUseFullWidthAndNativeControls() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "sv10.5b", query: "BLK")
        let filters = app.buttons["expansion.filters.open"]
        XCTAssertTrue(filters.waitForExistence(timeout: 20))
        filters.tap()
        let all = app.buttons["expansion.filters.ownership.all"]
        let owned = app.buttons["expansion.filters.ownership.owned"]
        let missing = app.buttons["expansion.filters.ownership.missing"]
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        XCTAssertTrue(owned.exists)
        XCTAssertTrue(missing.exists)
        let heading = app.staticTexts["Filtri"].firstMatch
        XCTAssertTrue(heading.exists)
        XCTAssertLessThan(all.frame.minX, heading.frame.minX - 20)
        XCTAssertGreaterThanOrEqual(all.frame.height, 44)
        XCTAssertEqual(all.frame.height, owned.frame.height, accuracy: 1)
        XCTAssertEqual(all.frame.height, missing.frame.height, accuracy: 1)
        XCTAssertEqual(all.frame.midY, owned.frame.midY, accuracy: 1)
        XCTAssertEqual(all.frame.midY, missing.frame.midY, accuracy: 1)
        XCTAssertTrue(all.isHittable && owned.isHittable && missing.isHittable)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Full-width glass filter chips"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["expansion.filters.done"].tap()
    }

    func testGrayscaleGridAndPersistedOwnershipFilter() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "2024sv", query: "MCD24")
        let options = app.buttons["expansion.presentation.open"]
        XCTAssertTrue(options.waitForExistence(timeout: 20))
        options.tap()
        let layout = app.segmentedControls["expansion.presentation.layout"]
        let grid = layout.buttons["Griglia"]
        XCTAssertTrue(grid.waitForExistence(timeout: 10))
        if !grid.isSelected { grid.tap() }
        let grayscale = app.switches["expansion.presentation.grayMissingArtwork"]
        XCTAssertTrue(grayscale.waitForExistence(timeout: 10))
        if !grayscale.isHittable { app.swipeUp() }
        if grayscale.value as? String == "0" { grayscale.tap() }
        XCTAssertEqual(grayscale.value as? String, "1")
        app.buttons["expansion.presentation.done"].tap()
        let first = app.descendants(matching: .any)["expansion.card.2024sv-1_it-IT"].firstMatch
        let second = app.descendants(matching: .any)["expansion.card.2024sv-2_it-IT"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 3)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Grid with grayscale missing artwork"; shot.lifetime = .keepAlways; add(shot)
        let filters = app.buttons["expansion.filters.open"]
        XCTAssertTrue(filters.waitForExistence(timeout: 10))
        filters.tap()
        let missing = app.buttons["expansion.filters.ownership.missing"]
        XCTAssertTrue(missing.waitForExistence(timeout: 10))
        missing.tap()
        app.buttons["expansion.filters.done"].tap()
        XCTAssertTrue(second.waitForExistence(timeout: 15))
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: first)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 15), .completed)
        app.terminate()
        app.launch()
        openInternationalSet(app, code: "2024sv", query: "MCD24")
        XCTAssertTrue(second.waitForExistence(timeout: 30))
        XCTAssertFalse(first.exists)
        filters.tap()
        XCTAssertTrue(missing.waitForExistence(timeout: 10))
        XCTAssertTrue(missing.isSelected)
        app.buttons["expansion.filters.ownership.all"].tap()
        app.buttons["expansion.filters.done"].tap()
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        options.tap()
        XCTAssertTrue(grayscale.waitForExistence(timeout: 10))
        XCTAssertEqual(grayscale.value as? String, "1")
        grayscale.tap()
        let list = layout.buttons["Lista"]
        list.tap()
        if !grayscale.isHittable { app.swipeUp() }
        XCTAssertEqual(grayscale.value as? String, "0")
        grayscale.tap()
        app.buttons["expansion.presentation.done"].tap()
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        let listShot = XCTAttachment(screenshot: app.screenshot())
        listShot.name = "List with grayscale missing artwork"; listShot.lifetime = .keepAlways; add(listShot)
        options.tap()
        XCTAssertTrue(grayscale.waitForExistence(timeout: 10))
        if !grayscale.isHittable { app.swipeUp() }
        XCTAssertEqual(grayscale.value as? String, "1")
        grayscale.tap()
        if !layout.buttons["Binder"].isHittable { app.swipeDown() }
        layout.buttons["Binder"].tap()
        if !grayscale.isHittable { app.swipeUp() }
        XCTAssertEqual(grayscale.value as? String, "1")
        grayscale.tap()
        app.buttons["expansion.presentation.done"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["expansion.binder.pockets"].firstMatch.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 2)
        let binderShot = XCTAttachment(screenshot: app.screenshot())
        binderShot.name = "Binder with grayscale disabled"; binderShot.lifetime = .keepAlways; add(binderShot)
        options.tap()
        XCTAssertTrue(grayscale.waitForExistence(timeout: 10))
        if !grayscale.isHittable { app.swipeUp() }
        XCTAssertEqual(grayscale.value as? String, "0")
        grayscale.tap()
        if !grid.isHittable { app.swipeDown() }
        grid.tap()
        app.buttons["expansion.presentation.done"].tap()
    }

    func testOptionalGridPriceShowsCachedListing() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "sv10.5b", query: "BLK")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText("003")
        let card = app.buttons["expansion.card.sv10.5b-003_it-IT"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        // The detail warms the exact printing's existing on-device price cache.
        card.tap()
        let price = app.buttons["cardLens.price"]
        XCTAssertTrue(price.waitForExistence(timeout: 25))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        let options = app.buttons["expansion.presentation.open"]
        options.tap()
        let priceToggle = app.switches["expansion.presentation.grid.price"]
        let numberToggle = app.switches["expansion.presentation.grid.number"]
        let codeToggle = app.switches["expansion.presentation.grid.setCode"]
        let nameToggle = app.switches["expansion.presentation.grid.name"]
        let ownershipToggle = app.switches["expansion.presentation.grid.ownership"]
        func set(_ toggle: XCUIElement, to value: String) {
            XCTAssertTrue(toggle.waitForExistence(timeout: 10))
            if !toggle.isHittable { app.swipeUp() }
            if toggle.value as? String != value {
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5)).tap()
            }
            XCTAssertEqual(toggle.value as? String, value)
        }
        let original = [priceToggle, numberToggle, codeToggle, nameToggle, ownershipToggle].map { $0.value as? String ?? "0" }
        set(priceToggle, to: "1")
        set(numberToggle, to: "1")
        set(codeToggle, to: "0")
        set(nameToggle, to: "1")
        set(ownershipToggle, to: "1")
        app.buttons["expansion.presentation.done"].tap()
        let cachedPrice = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Prezzo in cache", "€"), object: card)
        XCTAssertEqual(XCTWaiter.wait(for: [cachedPrice], timeout: 15), .completed)
        Thread.sleep(forTimeInterval: 2)
        let inlineHeight = card.frame.height
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Grid with inline number and price"; shot.lifetime = .keepAlways; add(shot)
        options.tap()
        set(codeToggle, to: "1")
        app.buttons["expansion.presentation.done"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        let taller = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in card.frame.height > inlineHeight + 4 }, object: card)
        XCTAssertEqual(XCTWaiter.wait(for: [taller], timeout: 15), .completed)
        let stacked = XCTAttachment(screenshot: app.screenshot())
        stacked.name = "Grid with set code and price on separate lines"; stacked.lifetime = .keepAlways; add(stacked)
        options.tap()
        XCTAssertEqual(priceToggle.value as? String, "1")
        for (toggle, value) in zip([priceToggle, numberToggle, codeToggle, nameToggle, ownershipToggle], original) {
            set(toggle, to: value)
        }
        app.buttons["expansion.presentation.done"].tap()
    }

    func testRepeatedLargeExpansionDetailNavigation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "sv08.5", query: "PRE")
        let first = app.descendants(matching: .any)["expansion.card.sv08.5-001_it-IT"].firstMatch
        for iteration in 0..<5 {
            XCTAssertTrue(first.waitForExistence(timeout: 20), "Grid cycle \(iteration)")
            first.tap()
            XCTAssertTrue(app.navigationBars["Exeggcute"].waitForExistence(timeout: 20), "Detail cycle \(iteration)")
            app.buttons["cardLens.sheet"].tap()
            XCTAssertTrue(app.buttons["cardLens.tab.play"].waitForExistence(timeout: 10))
            app.buttons["cardLens.tab.collection"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["cardLens.content.collection"].firstMatch.waitForExistence(timeout: 10))
            app.buttons["cardLens.tab.market"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["cardLens.content.market"].firstMatch.waitForExistence(timeout: 10))
            app.buttons["cardLens.closeSheet"].tap()
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(first.waitForExistence(timeout: 15))
        }
    }

    func testPrismaticFoilVariantsInFullscreen() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "sv08.5", query: "PRE")
        let first = app.descendants(matching: .any)["expansion.card.sv08.5-001_it-IT"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        first.tap()
        let artwork = app.buttons["cardLens.artwork"]
        XCTAssertTrue(artwork.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Master Ball")).firstMatch.waitForExistence(timeout: 20))
        artwork.tap()
        let stock = app.descendants(matching: .any)["cardFullscreen.stock"].firstMatch
        XCTAssertTrue(stock.waitForExistence(timeout: 15))
        let variants = app.buttons["Varianti"]
        XCTAssertTrue(variants.isEnabled)
        for finish in ["Poké Ball", "Master Ball"] {
            variants.tap()
            let option = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", finish)).firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 10))
            option.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] %@", finish), object: stock)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 15), .completed)
            // Allow the on-demand front and optical maps to settle before the evidence capture.
            Thread.sleep(forTimeInterval: 3)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "Prismatic fullscreen \(finish)"
            shot.lifetime = .keepAlways
            add(shot)
            stock.swipeLeft()
            XCTAssertTrue(stock.label.contains(finish))
        }
        app.buttons["xmark"].tap()
        XCTAssertTrue(artwork.waitForExistence(timeout: 10))
    }

    func testMunkidoriStandardFoilsInFullscreen() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "sv08.5", query: "PRE")
        let filter = app.searchFields.firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 15))
        filter.tap()
        filter.typeText("044")
        let card = app.descendants(matching: .any)["expansion.card.sv08.5-044_it-IT"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        let artwork = app.buttons["cardLens.artwork"]
        XCTAssertTrue(artwork.waitForExistence(timeout: 20))
        artwork.tap()
        let stock = app.descendants(matching: .any)["cardFullscreen.stock"].firstMatch
        XCTAssertTrue(stock.waitForExistence(timeout: 15))
        let variants = app.buttons["Varianti"]
        for finish in ["Reverse", "Olografica", "Poké Ball", "Master Ball"] {
            variants.tap()
            let option = app.buttons.matching(NSPredicate(format: "label ENDSWITH[c] %@", finish)).firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 10), finish)
            option.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] %@", finish), object: stock)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 15), .completed)
            Thread.sleep(forTimeInterval: 3)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "Munkidori PRE 044 \(finish)"
            shot.lifetime = .keepAlways
            add(shot)
        }
        app.buttons["xmark"].tap()
        XCTAssertTrue(artwork.waitForExistence(timeout: 10))
    }

    func testNamedParallelsASCAndBlackWhite() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        for (code, query, number, finishes) in [
            ("me02.5", "ASC", "099", ["Dusk Ball", "Energia"]),
            ("sv10.5b", "BLK", "010", ["Poké Ball", "Master Ball"]),
            ("sv10.5w", "WHT", "010", ["Poké Ball", "Master Ball"])
        ] {
            app.launch()
            openInternationalSet(app, code: code, query: query)
            let filter = app.searchFields.firstMatch
            XCTAssertTrue(filter.waitForExistence(timeout: 15))
            filter.tap()
            filter.typeText(number)
            let card = app.descendants(matching: .any).matching(
                NSPredicate(format: "identifier BEGINSWITH %@", "expansion.card.\(code)-\(number)_it-IT")
            ).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 20))
            card.tap()
            let artwork = app.buttons["cardLens.artwork"]
            XCTAssertTrue(artwork.waitForExistence(timeout: 20))
            artwork.tap()
            let stock = app.descendants(matching: .any)["cardFullscreen.stock"].firstMatch
            XCTAssertTrue(stock.waitForExistence(timeout: 15))
            for finish in finishes {
                app.buttons["Varianti"].tap()
                let option = app.buttons.matching(NSPredicate(format: "label ENDSWITH[c] %@", finish)).firstMatch
                XCTAssertTrue(option.waitForExistence(timeout: 10), finish)
                option.tap()
                let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] %@", finish), object: stock)
                XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 15), .completed)
                Thread.sleep(forTimeInterval: 5)
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "\(query) \(number) \(finish)"
                shot.lifetime = .keepAlways
                add(shot)
            }
            app.terminate()
        }
    }

    func testAnniversaryClassicFamilyAndFoil() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "30th", query: "30C")
        let classic = app.buttons["Collezione Classica"].firstMatch
        XCTAssertTrue(classic.waitForExistence(timeout: 20))
        classic.tap()
        let filter = app.searchFields.firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 15))
        filter.tap()
        filter.typeText("014")
        let card = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "expansion.card.30th-c-014_it-IT")
        ).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        let artwork = app.buttons["cardLens.artwork"]
        XCTAssertTrue(artwork.waitForExistence(timeout: 20))
        artwork.tap()
        let stock = app.descendants(matching: .any)["cardFullscreen.stock"].firstMatch
        XCTAssertTrue(stock.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 5)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Anniversary Classic Pikachu"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testLunatoneSeparatesReprintsFromPhysicalVariants() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "me01", query: "MEG")
        let filter = app.searchFields.firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 15))
        filter.tap()
        filter.typeText("Lunatone")
        let card = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "expansion.card.me01-074_it-IT")
        ).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        XCTAssertTrue(app.navigationBars["Lunatone"].waitForExistence(timeout: 20))
        let meg = app.buttons["cardLens.reprint.me01-074_it-IT"]
        let asc = app.buttons["cardLens.reprint.me02.5-105_it-IT"]
        let mep = app.buttons["cardLens.reprint.mep-004_it-IT"]
        XCTAssertTrue(meg.waitForExistence(timeout: 15))
        XCTAssertTrue(asc.exists)
        XCTAssertTrue(mep.exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "cardLens.reprint.")).count, 3)
        let viewer = app.scrollViews["cardLens.viewer"]
        let tabBar = app.tabBars.firstMatch
        // The collection control is now inline above the reprint rail. Keep
        // navigation targets above the native tab bar instead.
        for _ in 0..<3 where !asc.isHittable || (tabBar.exists && asc.frame.maxY > tabBar.frame.minY) {
            viewer.swipeUp()
        }
        XCTAssertTrue(asc.isHittable)
        if tabBar.exists { XCTAssertLessThan(asc.frame.maxY, tabBar.frame.minY) }
        asc.tap()
        XCTAssertFalse(app.buttons["cardLens.closeSheet"].exists)
        let identity = app.staticTexts["cardLens.identity"].firstMatch
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] %@", "ASC"), object: identity)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 15), .completed)
        let current = app.buttons["cardLens.printing.me02.5-105_it-IT"]
        if !current.isHittable || (tabBar.exists && current.frame.maxY > tabBar.frame.minY) { viewer.swipeUp() }
        XCTAssertTrue(current.waitForExistence(timeout: 15))
        let duskBall = app.buttons["cardLens.printing.me02.5-105_it-IT__reverse+foil-duskball"]
        if !duskBall.exists {
            app.scrollViews["cardLens.variants"].swipeLeft()
        }
        XCTAssertTrue(duskBall.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["cardLens.printing.me01-074_it-IT__reverse"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Lunatone - tre ristampe, varianti ASC"
        shot.lifetime = .keepAlways
        add(shot)

        // Fullscreen variant picker must not mix a different printing's
        // physical finishes into the current group.
        let artwork = app.buttons["cardLens.artwork"]
        for _ in 0..<3 where artwork.frame.minY < 120 || !artwork.isHittable {
            viewer.swipeDown()
        }
        XCTAssertTrue(artwork.waitForExistence(timeout: 10))
        artwork.tap()
        let stock = app.descendants(matching: .any)["cardFullscreen.stock"].firstMatch
        XCTAssertTrue(stock.waitForExistence(timeout: 15))
        XCTAssertTrue(stock.label.contains("ASC"))
        app.buttons["Varianti"].tap()
        let megMenu = app.buttons.matching(NSPredicate(format: "label == %@", "MEG · 074")).firstMatch
        XCTAssertTrue(megMenu.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "ASC · 105 ·")).count, 4)
        megMenu.tap()
        let switched = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] %@", "MEG"), object: stock)
        XCTAssertEqual(XCTWaiter.wait(for: [switched], timeout: 15), .completed)
        app.buttons["Varianti"].tap()
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "ASC · 105 ·")).firstMatch.exists)
        let ascMenu = app.buttons.matching(NSPredicate(format: "label == %@", "ASC · 105")).firstMatch
        XCTAssertTrue(ascMenu.exists)
        ascMenu.tap()
        let reopened = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] %@", "ASC"), object: stock)
        XCTAssertEqual(XCTWaiter.wait(for: [reopened], timeout: 15), .completed)
        app.buttons["xmark"].tap()
    }

    func testArtistUsesSharedGridListAndBinderWithPushNavigation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "me05", query: "PBL")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText("085")
        let card = app.descendants(matching: .any)["expansion.card.me05-085_it-IT"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        XCTAssertTrue(app.navigationBars["Fomantis"].waitForExistence(timeout: 20))
        app.buttons["cardLens.sheet"].tap()
        XCTAssertTrue(app.buttons["cardLens.tab.collection"].waitForExistence(timeout: 10))
        app.buttons["cardLens.tab.collection"].tap()
        let info = app.scrollViews["cardLens.content.collection"]
        XCTAssertTrue(info.waitForExistence(timeout: 10))
        let artist = app.buttons["cardLens.illustratorLink"]
        for _ in 0..<15 where !artist.isHittable { info.swipeUp() }
        XCTAssertTrue(artist.isHittable)
        artist.tap()
        let artistBar = app.navigationBars["Jiro Sasumo"]
        XCTAssertTrue(artistBar.waitForExistence(timeout: 20))
        XCTAssertTrue(app.tabBars.buttons["Espansioni"].isHittable)
        let count = app.staticTexts["search.results.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 45))
        let initialCount = count.label
        XCTAssertNotEqual(initialCount, "0 risultati")

        let overflow = artistBar.buttons["toolbar.overflow"]
        func openOptions() {
            XCTAssertTrue(overflow.waitForExistence(timeout: 10))
            overflow.tap()
            let settings = app.buttons["search.presentation.open"]
            if settings.exists { settings.tap() } else { app.buttons["Personalizza vista"].tap() }
            XCTAssertTrue(app.segmentedControls["expansion.presentation.layout"].waitForExistence(timeout: 10))
        }
        let layouts = app.segmentedControls["expansion.presentation.layout"]
        openOptions()
        let modes = ["Griglia", "Lista", "Binder"]
        let original = modes.first { layouts.buttons[$0].exists && layouts.buttons[$0].isSelected } ?? "Griglia"
        layouts.buttons["Griglia"].tap()
        let columns = app.segmentedControls["expansion.presentation.grid.columns"]
        XCTAssertTrue(columns.waitForExistence(timeout: 10))
        let originalColumns = ["2", "3", "4"].first { columns.buttons[$0].isSelected } ?? "3"
        columns.buttons["4"].tap()
        app.buttons["expansion.presentation.done"].tap()
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        let results = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "search.result."))
        XCTAssertTrue(results.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(count.label, initialCount)
        Thread.sleep(forTimeInterval: 3)
        let grid = XCTAttachment(screenshot: app.screenshot())
        grid.name = "Jiro Sasumo shared four-column grid"; grid.lifetime = .keepAlways; add(grid)
        openOptions()
        layouts.buttons["Lista"].tap()
        app.buttons["expansion.presentation.done"].tap()
        XCTAssertTrue(results.firstMatch.waitForExistence(timeout: 10))
        let list = XCTAttachment(screenshot: app.screenshot())
        list.name = "Jiro Sasumo shared list with artwork"; list.lifetime = .keepAlways; add(list)
        openOptions()
        layouts.buttons["Binder"].tap()
        app.buttons["expansion.presentation.done"].tap()
        XCTAssertTrue(app.buttons["expansion.binder.next"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        let binder = XCTAttachment(screenshot: app.screenshot())
        binder.name = "Jiro Sasumo shared binder"; binder.lifetime = .keepAlways; add(binder)
        openOptions()
        layouts.buttons["Griglia"].tap()
        columns.buttons[originalColumns].tap()
        layouts.buttons[original].tap()
        app.buttons["expansion.presentation.done"].tap()
        XCTAssertTrue(artistBar.buttons["BackButton"].waitForExistence(timeout: 10))
        artistBar.buttons["BackButton"].tap()
        XCTAssertTrue(app.navigationBars["Fomantis"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["cardLens.artwork"].isHittable)
    }

    func testCardMetadataLinksToExactIllustratorAndPokedex() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "sv10.5b", query: "BLK")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText("100")
        let cardID = "sv10.5b-100_it-IT"
        let card = app.descendants(matching: .any)["expansion.card.\(cardID)"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        XCTAssertTrue(app.navigationBars["Volcarona"].waitForExistence(timeout: 20))
        app.buttons["cardLens.sheet"].tap()
        XCTAssertTrue(app.buttons["cardLens.tab.collection"].waitForExistence(timeout: 10))
        app.buttons["cardLens.tab.collection"].tap()
        let info = app.scrollViews["cardLens.content.collection"]
        XCTAssertTrue(info.waitForExistence(timeout: 10))
        let artist = app.buttons["cardLens.illustratorLink"]
        let finish = app.staticTexts["Finitura"]
        for _ in 0..<15 where !artist.isHittable || !finish.isHittable { info.swipeUp() }
        XCTAssertTrue(artist.isHittable)
        XCTAssertTrue(finish.isHittable)
        XCTAssertTrue(app.staticTexts["Olografica"].isHittable)
        let metadataShot = XCTAttachment(screenshot: app.screenshot())
        metadataShot.name = "Complete flat metadata including finish"
        metadataShot.lifetime = .keepAlways; add(metadataShot)

        artist.tap()
        let artistBar = app.navigationBars["AKIRA EGAWA"]
        XCTAssertTrue(artistBar.waitForExistence(timeout: 30))
        XCTAssertTrue(app.tabBars.buttons["Espansioni"].isHittable, "Artist must push outside the Info sheet")
        XCTAssertFalse(app.buttons["cardLens.closeSheet"].exists)
        XCTAssertTrue(app.staticTexts["search.results.count"].waitForExistence(timeout: 45))
        let artistSearch = app.searchFields.matching(NSPredicate(format: "placeholderValue == %@", "Cerca le carte di questo illustratore")).firstMatch
        XCTAssertTrue(artistSearch.waitForExistence(timeout: 15))
        artistSearch.tap(); artistSearch.typeText("Volcarona")
        let artistCard = app.buttons["search.result.\(cardID)"]
        XCTAssertTrue(artistCard.waitForExistence(timeout: 20))
        let artistShot = XCTAttachment(screenshot: app.screenshot())
        artistShot.name = "Exact artist scope refined by card name"
        artistShot.lifetime = .keepAlways; add(artistShot)
        artistCard.tap()
        XCTAssertTrue(app.navigationBars["Volcarona"].waitForExistence(timeout: 20))
        app.navigationBars["Volcarona"].buttons.firstMatch.tap()
        XCTAssertTrue(artistBar.waitForExistence(timeout: 15))
        let artistBack = artistBar.buttons["BackButton"]
        if !artistBack.isHittable { artistBar.buttons["Chiudi"].tap() }
        XCTAssertTrue(artistBack.waitForExistence(timeout: 10))
        artistBack.tap()
        XCTAssertTrue(app.navigationBars["Volcarona"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["cardLens.artwork"].isHittable)
        XCTAssertFalse(app.buttons["cardLens.closeSheet"].exists)
        app.buttons["cardLens.sheet"].tap()
        XCTAssertTrue(app.buttons["cardLens.tab.collection"].waitForExistence(timeout: 10))
        app.buttons["cardLens.tab.collection"].tap()
        let species = app.buttons["cardLens.pokemonLink.637"]
        for _ in 0..<15 where !species.isHittable { info.swipeUp() }
        XCTAssertTrue(species.isHittable)
        species.tap()
        let printings = app.staticTexts["Stampe"]
        XCTAssertTrue(app.staticTexts["#0637"].waitForExistence(timeout: 40))
        XCTAssertTrue(app.tabBars.buttons["Espansioni"].isHittable, "Pokédex must push outside the Info sheet")
        XCTAssertFalse(app.buttons["cardLens.closeSheet"].exists)
        XCTAssertTrue(printings.waitForExistence(timeout: 20))
        let pokedexShot = XCTAttachment(screenshot: app.screenshot())
        pokedexShot.name = "Linked Pokédex species"
        pokedexShot.lifetime = .keepAlways; add(pokedexShot)
        app.navigationBars.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Volcarona"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["cardLens.artwork"].isHittable)
    }

    func testGlobalSearchBySetAbbreviationAndCollectorNumber() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        let global = app.buttons["topbar.search"]
        XCTAssertTrue(global.waitForExistence(timeout: 45))
        global.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        search.tap()
        search.typeText("PAR 183")
        let card = app.descendants(matching: .any)["search.result.sv04-183_it-IT"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 60), "PAR 183 must find its exact printing")
        card.tap()
        XCTAssertTrue(app.navigationBars["Crustle"].waitForExistence(timeout: 20))
    }

    func testSharedBrowserGlobalSearchAndOwnedCollection() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        let global = app.buttons["topbar.search"]
        XCTAssertTrue(global.waitForExistence(timeout: 45))
        global.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        search.tap(); search.typeText("Fomantis")
        let count = app.staticTexts["search.results.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 45))
        let found = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "search.result.")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 20))
        found.tap()
        XCTAssertTrue(app.navigationBars["Fomantis"].waitForExistence(timeout: 20))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Global search grouped card detail"; shot.lifetime = .keepAlways; add(shot)

        // Reopening retains the normal Home entry point and the real QA collection.
        app.terminate()
        app.launch()
        let collection = app.buttons["home.myCollection"]
        XCTAssertTrue(collection.waitForExistence(timeout: 45))
        collection.tap()
        let owned = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "myCollection.card.")).firstMatch
        XCTAssertTrue(owned.waitForExistence(timeout: 40))
        let ownedBrowser = XCTAttachment(screenshot: app.screenshot())
        ownedBrowser.name = "Owned collection shared browser"; ownedBrowser.lifetime = .keepAlways; add(ownedBrowser)
        owned.tap()
        XCTAssertTrue(app.buttons["cardLens.artwork"].waitForExistence(timeout: 20))
    }

    func testCompactMarketUsesRealFinishAndHistoryOnlyInMarket() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "sv10.5b", query: "BLK")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText("100")
        let card = app.descendants(matching: .any)["expansion.card.sv10.5b-100_it-IT"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        XCTAssertTrue(app.navigationBars["Volcarona"].waitForExistence(timeout: 20))
        app.buttons["cardLens.sheet"].tap()
        let collection = app.buttons["cardLens.tab.collection"]
        XCTAssertTrue(collection.waitForExistence(timeout: 10))
        collection.tap()
        let info = app.scrollViews["cardLens.content.collection"]
        XCTAssertTrue(info.waitForExistence(timeout: 10))
        let finish = app.staticTexts["Finitura"]
        for _ in 0..<12 where !finish.isHittable { info.swipeUp() }
        XCTAssertTrue(finish.isHittable)
        XCTAssertFalse(app.staticTexts["Storico prezzi"].exists)

        let market = app.buttons["cardLens.tab.market"]
        market.tap()
        let marketScroll = app.scrollViews["cardLens.content.market"]
        XCTAssertTrue(marketScroll.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Olografica"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Standard"].exists)
        XCTAssertFalse(app.staticTexts["holo"].exists)
        let cardmarket = app.descendants(matching: .any)["cardDetail.marketHero.open.cardmarket"].firstMatch
        XCTAssertTrue(cardmarket.waitForExistence(timeout: 10))
        XCTAssertTrue(cardmarket.isHittable)
        let marketShot = XCTAttachment(screenshot: app.screenshot())
        marketShot.name = "Mercato Volcarona actual holographic finish"
        marketShot.lifetime = .keepAlways; add(marketShot)
        let history = app.staticTexts["Storico prezzi"]
        for _ in 0..<8 where !history.isHittable { marketScroll.swipeUp() }
        XCTAssertTrue(history.isHittable)
        marketScroll.swipeUp()
        let historyShot = XCTAttachment(screenshot: app.screenshot())
        historyShot.name = "Mercato dated observation selector"
        historyShot.lifetime = .keepAlways; add(historyShot)
        app.buttons["cardLens.closeSheet"].tap()
        XCTAssertTrue(app.navigationBars["Volcarona"].waitForExistence(timeout: 10))
    }

    func testQuaxlyRegularNeverShowsStampedMinimumFromLegacyCache() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "sv08", query: "SSP")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        search.typeText("050")
        let regular = app.descendants(matching: .any)["expansion.card.sv08-050_it-IT"].firstMatch
        XCTAssertTrue(regular.waitForExistence(timeout: 20))
        regular.tap()
        XCTAssertTrue(app.navigationBars["Quaxly"].waitForExistence(timeout: 20))
        app.buttons["cardLens.sheet"].tap()
        let market = app.buttons["cardLens.tab.market"]
        XCTAssertTrue(market.waitForExistence(timeout: 10))
        market.tap()
        XCTAssertTrue(app.scrollViews["cardLens.content.market"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Normale"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Prezzo non verificato per questa stampa"].waitForExistence(timeout: 20))
        let wrongPrice = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "59,90"
        )).firstMatch
        XCTAssertFalse(wrongPrice.exists, "The selected regular finish must never inherit the stamped minimum")
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = "Quaxly SSP 050 regular price isolated from stamped variant"
        evidence.lifetime = .keepAlways
        add(evidence)

        app.buttons["cardLens.closeSheet"].tap()
        let stamped = app.buttons["cardLens.printing.sv08-050_it-IT__normal+stamp-horizons"]
        let viewer = app.scrollViews["cardLens.viewer"]
        let tabBar = app.tabBars.firstMatch
        for _ in 0..<4 where !stamped.isHittable || (tabBar.exists && stamped.frame.maxY > tabBar.frame.minY) {
            viewer.swipeUp()
        }
        XCTAssertTrue(stamped.waitForExistence(timeout: 15))
        XCTAssertTrue(stamped.isHittable)
        stamped.tap()
        let english = app.staticTexts["Immagine EN"]
        XCTAssertTrue(english.waitForExistence(timeout: 20))
        let artwork = app.buttons["cardLens.artwork"]
        for _ in 0..<4 where !artwork.isHittable || artwork.frame.minY < 120 {
            viewer.swipeDown()
        }
        XCTAssertTrue(artwork.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 3)
        let scan = XCTAttachment(screenshot: app.screenshot())
        scan.name = "Quaxly SSP 050 genuine Horizons stamped EN artwork"
        scan.lifetime = .keepAlways
        add(scan)
    }

    func testCompactCardDetailActionsRemainAccessible() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "sv10.5b", query: "BLK")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText("003")
        let card = app.descendants(matching: .any)["expansion.card.sv10.5b-003_it-IT"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        let bar = app.navigationBars["Serperior-ex"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20))
        let info = app.buttons["cardLens.sheet"]
        let copies = app.buttons["cardLens.copies"]
        XCTAssertTrue(info.waitForExistence(timeout: 15))
        XCTAssertTrue(copies.waitForExistence(timeout: 15))
        XCTAssertTrue(info.isHittable)
        XCTAssertLessThan(info.frame.minY, copies.frame.minY)
        Thread.sleep(forTimeInterval: 3)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Serperior-ex compact detail"; shot.lifetime = .keepAlways; add(shot)
        copies.tap()
        XCTAssertTrue(app.buttons["cardLens.closeSheet"].waitForExistence(timeout: 10))
        app.buttons["cardLens.closeSheet"].tap()
        info.tap()
        XCTAssertTrue(app.buttons["cardLens.closeSheet"].waitForExistence(timeout: 10))
        app.buttons["cardLens.closeSheet"].tap()
        XCTAssertTrue(copies.waitForExistence(timeout: 10))
        let price = app.buttons["cardLens.price"]
        // Network availability is not a prerequisite for the detail. When
        // the exact current minimum is present, it must open Mercato directly.
        if price.waitForExistence(timeout: 4) {
            price.tap()
            let market = app.buttons["cardLens.tab.market"]
            XCTAssertTrue(market.waitForExistence(timeout: 10))
            XCTAssertTrue(market.isSelected)
            app.buttons["cardLens.closeSheet"].tap()
        }
    }

    func testDeltaDominionMagmortarSearchAndReturn() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(it)"]
        app.launch()
        openInternationalSet(app, code: "me06", query: "DLR")
        let filter = app.searchFields.firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 15))
        filter.tap()
        filter.typeText("107")
        let magmortar = app.descendants(matching: .any)["expansion.card.me06-107_it-IT"].firstMatch
        XCTAssertTrue(magmortar.waitForExistence(timeout: 20))
        for _ in 0..<3 {
            magmortar.tap()
            XCTAssertTrue(app.navigationBars["Magmortar"].waitForExistence(timeout: 20))
            XCTAssertTrue(app.buttons["cardLens.artwork"].waitForExistence(timeout: 10))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(magmortar.waitForExistence(timeout: 15))
            XCTAssertEqual(filter.value as? String, "107")
        }
    }

    private func openInternationalSet(_ app: XCUIApplication, code: String, query: String) {
        let expansions = app.tabBars.buttons["Espansioni"]
        XCTAssertTrue(expansions.waitForExistence(timeout: 45))
        expansions.tap()
        let international = app.buttons["Internazionale"]
        if international.exists && !international.isSelected { international.tap() }
        let search = app.textFields["expansions.catalog.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        search.typeText(query)
        let set = app.buttons["expansions.set.\(code).it-IT"]
        XCTAssertTrue(set.waitForExistence(timeout: 20))
        set.tap()
    }

    func testHistoricalTrainerReprintsFromExistingCatalog() throws {
        continueAfterFailure = false
        let examples = [
            (name: "Ultra Ball", current: "me01-131_it-IT", historical: "bw5-102_it-IT", number: "102"),
            (name: "Ordini del Capo", current: "me01-114_it-IT", historical: "swsh2-154_it-IT", number: "154")
        ]

        for example in examples {
            let app = XCUIApplication()
            app.launchArguments += ["-AppleLanguages", "(it)"]
            app.launch()
            openInternationalSet(app, code: "me01", query: "MEG")
            let filter = app.searchFields.firstMatch
            XCTAssertTrue(filter.waitForExistence(timeout: 20))
            filter.tap()
            filter.typeText(example.name)
            let current = app.descendants(matching: .any)["expansion.card." + example.current].firstMatch
            XCTAssertTrue(current.waitForExistence(timeout: 20))
            current.tap()
            XCTAssertTrue(app.navigationBars[example.name].waitForExistence(timeout: 20))

            let rail = app.scrollViews["cardLens.reprints"]
            let viewer = app.scrollViews["cardLens.viewer"]
            let tabBar = app.tabBars.firstMatch
            XCTAssertTrue(rail.waitForExistence(timeout: 15))
            for _ in 0..<4 where !rail.isHittable || (tabBar.exists && rail.frame.maxY > tabBar.frame.minY) {
                viewer.swipeUp()
            }
            if example.current == "me01-131_it-IT" {
                let anniversary = app.buttons.matching(NSPredicate(
                    format: "identifier BEGINSWITH %@", "cardLens.reprint.30th-128_it-IT"
                )).firstMatch
                XCTAssertTrue(anniversary.waitForExistence(timeout: 10), "Previously null bundled family must be visible")
            }
            let historical = app.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH %@", "cardLens.reprint." + example.historical
            )).firstMatch
            // A fast swipe can skip past a lazy rail's target. Drag one
            // small page at a time, correcting direction if the button
            // already exists but its center is offscreen.
            for _ in 0..<12 where !historical.isHittable {
                if tabBar.exists && rail.frame.maxY > tabBar.frame.minY {
                    viewer.swipeUp()
                    continue
                }
                let needsRight = historical.exists && historical.frame.midX < rail.frame.midX
                let start = rail.coordinate(withNormalizedOffset: CGVector(dx: needsRight ? 0.25 : 0.75, dy: 0.5))
                let end = rail.coordinate(withNormalizedOffset: CGVector(dx: needsRight ? 0.75 : 0.25, dy: 0.5))
                start.press(forDuration: 0.15, thenDragTo: end)
            }
            XCTAssertTrue(historical.exists, "Historical printing must be visible for " + example.name)
            if !historical.isHittable {
                let evidence = XCTAttachment(screenshot: app.screenshot())
                evidence.name = "Historical rail hit test " + example.name
                evidence.lifetime = .keepAlways
                add(evidence)
            }
            XCTAssertTrue(historical.isHittable, "Rail target exists but is offscreen: " + example.name)
            historical.tap()
            let identity = app.staticTexts["cardLens.identity"].firstMatch
            let updated = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label CONTAINS[c] %@", example.number), object: identity
            )
            XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 15), .completed)
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Historical trainer reprint " + example.name
            screenshot.lifetime = .keepAlways
            add(screenshot)
            app.terminate()
        }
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
