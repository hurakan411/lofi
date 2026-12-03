import XCTest

final class AquariumTests: XCTestCase {
    func testCollectionRanksStorySoundModalAndReturnToWork() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--preview-world=aquarium-night", "--preview-rank=5", "--ui-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["startWork"].waitForExistence(timeout: 10))
        app.buttons["tab_コレクション"].tap()
        let collection = app.buttons["collection_aquarium-night"]
        for _ in 0..<5 {
            if collection.exists && collection.isHittable && collection.frame.maxY < app.frame.height - 120 { break }
            app.swipeUp()
        }
        XCTAssertTrue(collection.waitForExistence(timeout: 5))
        collection.tap()
        XCTAssertTrue(app.buttons["useCollectionScene"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["readCollectionStory"].exists)
        for rank in 1...5 {
            app.buttons["ランク\(rank)を表示"].tap()
            XCTAssertTrue(app.buttons["collectionRank_\(rank)"].isSelected)
            XCTAssertTrue(app.otherElements["collectionDetailArtwork"].exists)
        }
        let detail = XCTAttachment(screenshot: app.screenshot())
        detail.name = "Aquarium collection rank five"; detail.lifetime = .keepAlways; add(detail)
        app.buttons["readCollectionStory"].tap()
        XCTAssertTrue(app.staticTexts["夜勤のもうひとり"].waitForExistence(timeout: 5))
        for rank in 1...5 {
            app.buttons["第\(rank)話を表示"].tap()
            XCTAssertTrue(app.staticTexts["storyChapter_\(rank)"].waitForExistence(timeout: 5))
        }
        let reader = XCTAttachment(screenshot: app.screenshot())
        reader.name = "Aquarium story final chapter"; reader.lifetime = .keepAlways; add(reader)
        app.buttons["物語を閉じる"].tap()
        XCTAssertTrue(app.staticTexts["storyChapter_5"].waitForNonExistence(timeout: 5))
        app.buttons["collectionSoundSettings"].tap()
        XCTAssertTrue(app.buttons["toggleSound_aquarium-writing"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["toggleSound_aquarium-deep"].exists)
        XCTAssertFalse(app.buttons["toggleSound_festival-taiko"].exists)
        app.buttons["閉じる"].tap()
        XCTAssertTrue(app.buttons["toggleSound_aquarium-writing"].waitForNonExistence(timeout: 5))
        let use = app.buttons["useCollectionScene"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: use)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        use.tap()
        XCTAssertTrue(app.buttons["startWork"].waitForExistence(timeout: 5))
    }
}
