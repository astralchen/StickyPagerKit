import XCTest

@MainActor
final class HeaderlessPagerTests: XCTestCase {
    func testNavigationSafeAreaAndPagingWithoutHeader() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["demo.openHeaderless"].tap()

        let tabs = app.collectionViews["sp.tabBar.collection"]
        let label = app.staticTexts["demo.mixed.label"]
        XCTAssertTrue(label.waitForExistence(timeout: 5))
        XCTAssertEqual(tabs.frame.minY, app.navigationBars.firstMatch.frame.maxY, accuracy: 1)
        XCTAssertEqual(label.frame.minY, tabs.frame.maxY + 12, accuracy: 1)

        app.buttons["sp.tab.1"].tap()
        let table = app.tables["demo.list"].firstMatch
        func assertFullSize(file: StaticString = #filePath, line: UInt = #line) {
            let window = app.windows.firstMatch.frame
            let frame = table.frame
            XCTAssertEqual(frame.minX, window.minX, accuracy: 0.001, file: file, line: line)
            XCTAssertEqual(frame.minY, window.minY, accuracy: 0.001, file: file, line: line)
            XCTAssertEqual(frame.width, window.width, accuracy: 0.001, file: file, line: line)
            XCTAssertEqual(frame.height, window.height, accuracy: 0.001, file: file, line: line)
        }
        XCTAssertTrue(table.cells.firstMatch.waitForExistence(timeout: 5))
        assertFullSize()
        XCTAssertEqual(table.cells.firstMatch.frame.minY, tabs.frame.maxY, accuracy: 1)
        table.swipeUp()
        assertFullSize()
        XCTAssertEqual(tabs.frame.minY, app.navigationBars.firstMatch.frame.maxY, accuracy: 1)
        app.buttons["sp.tab.0"].tap()
        XCTAssertEqual(label.frame.minY, tabs.frame.maxY + 12, accuracy: 1)
    }
}
