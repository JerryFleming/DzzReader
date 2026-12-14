import XCTest

/// The search box on top of 目录, in both readers.
final class TocSearchUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    func saveShot(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        if let dir = ProcessInfo.processInfo.environment["DZZ_SHOTS"] {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private var field: XCUIElement { app.descendants(matching: .any)["tocSearchField"].firstMatch }
    private var rows: XCUIElementQuery { app.collectionViews["tocList"].buttons }

    /// 1646 成实论: many 卷 with many 品.
    func testBookContentsSearch() {
        XCTAssertTrue(app.staticTexts["阿含部"].waitForExistence(timeout: 30))
        let shelfField = app.searchFields.firstMatch
        shelfField.tap()
        shelfField.typeText("1646")
        let book = app.collectionViews["shelfSearchResults"].staticTexts
            .matching(NSPredicate(format: "label BEGINSWITH '1646 ·'")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 10))
        book.tap()
        let text = app.textViews["chapterText"]
        XCTAssertTrue(text.waitForExistence(timeout: 30))
        sleep(1)
        text.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["chaptersButton"].waitForExistence(timeout: 5))
        app.buttons["chaptersButton"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        sleep(1)
        saveShot("toc-search-closed")

        field.tap()
        field.typeText("无此品名")
        XCTAssertTrue(rows.firstMatch.waitForNonExistence(timeout: 5))
        saveShot("toc-search-none")
        app.buttons["清除"].firstMatch.tap()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))

        // 無 is traditional; the titles are simplified.
        field.typeText("無明")
        let hit = rows.matching(NSPredicate(format: "identifier BEGINSWITH 'section-' AND label CONTAINS '无明'")).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 5))
        XCTAssertTrue(hit.isHittable)
        for section in rows.matching(NSPredicate(format: "identifier BEGINSWITH 'section-'")).allElementsBoundByIndex {
            XCTAssertTrue(section.label.contains("无明"), section.label)
        }
        saveShot("toc-search-results")

        // 完成 on the keyboard only puts the keyboard away.
        app.toolbars.buttons["完成"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["目录"].exists)

        let chapter = hit.identifier.split(separator: "-")[1]
        let chapterTitle = app.buttons["chapter-\(chapter)"].label
        hit.tap()
        XCTAssertTrue(app.navigationBars["目录"].waitForNonExistence(timeout: 5))
        sleep(1)
        if !app.staticTexts["chapterTitle"].exists {
            text.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.staticTexts["chapterTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["chapterTitle"].label, chapterTitle)

        // Clearing a search goes back to the current place, not the top.
        app.buttons["chaptersButton"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        sleep(1)
        field.tap()
        field.typeText("卷")
        sleep(1)
        app.buttons["清除"].firstMatch.tap()
        sleep(1)
        saveShot("toc-search-cleared")
        XCTAssertTrue(hit.exists && hit.isHittable, "current section not on screen after clearing")
    }

    func testChantContentsSearch() {
        let tab = app.tabBars.firstMatch.buttons["诵经"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30))
        tab.tap()
        let book = app.collectionViews["chantShelf"].staticTexts["佛教念诵集"].firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 5))
        book.tap()
        let text = app.descendants(matching: .any)["chantText"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        sleep(1)
        text.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["chantContentsButton"].waitForExistence(timeout: 5))
        app.buttons["chantContentsButton"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        sleep(1)
        field.tap()
        field.typeText("心經")
        let heart = rows["般若波罗蜜多心经"]
        XCTAssertTrue(heart.waitForExistence(timeout: 5))
        XCTAssertFalse(rows["大佛顶首楞严神咒"].exists)
        saveShot("toc-search-chant")
        heart.tap()
        XCTAssertTrue(app.navigationBars["目录"].waitForNonExistence(timeout: 5))
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label == '般若波罗蜜多心经'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.isHittable)
    }
}
