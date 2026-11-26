import XCTest

@MainActor
final class NestedPagerGestureTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        UITestOrientation.set(.portrait)
        app.launchArguments = ["--open-nested", "--window-regression"]
        if name.contains("testLongListIndicatorAfterSwipingToBottom") {
            app.launchArguments = ["--window-regression", "--measure-indicator-end"]
        }
        if name.contains("RTL") {
            app.launchArguments.append("--rtl")
        }
        app.launch()
    }

    func testLongListIndicatorAfterSwipingToBottom() throws {
        let entry = app.buttons["双层分页演示"]
        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        entry.tap()
        let list = app.tables["nested.长列表"]
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        let last = list.cells.containing(.staticText, identifier: "内容 100").firstMatch
        for _ in 0 ..< 16 {
            list.swipeUp(velocity: .fast)
            if last.exists, last.isHittable, last.value is String {
                break
            }
        }
        XCTAssertTrue(last.isHittable)
        let data = try XCTUnwrap((last.value as? String)?.data(using: .utf8), "未取得手势结束且列表到底时的滑块位置")
        let values = try JSONDecoder().decode([String: Double].self, from: data)
        let actual = try XCTUnwrap(values["actual"])
        let native = try XCTUnwrap(values["native"])
        let safeBottom = try XCTUnwrap(values["safeBottom"])
        print("真实拖动到第 100 行：滑块底端 \(actual)，原生底端 \(native)，安全区底边 \(safeBottom)")
        XCTAssertLessThanOrEqual(actual, safeBottom + 1)
        XCTAssertEqual(actual, native, accuracy: 1)
    }

    func testVerticalHandoffAndReadingPosition() {
        let tab = app.buttons["专题"]
        let list = app.tables["nested.长列表"]
        XCTAssertTrue(list.waitForExistence(timeout: 8))
        let expanded = tab.frame.midY
        let window = app.windows.firstMatch
        func drag(from: CGFloat, to: CGFloat) {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from)).press(
                forDuration: 0.06,
                thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)),
                withVelocity: .slow,
                thenHoldForDuration: 0.2
            )
        }
        drag(from: 0.84, to: 0.40)
        let pinned = tab.frame.midY
        XCTAssertLessThan(pinned, expanded - 40)
        let marker = list.staticTexts["内容 8"]
        XCTAssertTrue(marker.isHittable)
        let readingY = marker.frame.midY
        app.buttons["空列表"].tap()
        XCTAssertTrue(app.tables["nested.空列表"].isHittable)
        XCTAssertEqual(tab.frame.midY, pinned, accuracy: 1)
        app.buttons["长列表"].tap()
        XCTAssertEqual(marker.frame.midY, readingY, accuracy: 2)
        drag(from: 0.55, to: 0.62)
        XCTAssertEqual(tab.frame.midY, pinned, accuracy: 1)
        XCTAssertGreaterThan(marker.frame.midY, readingY + 15)
        drag(from: 0.36, to: 0.88)
        XCTAssertEqual(tab.frame.midY, expanded, accuracy: 2)
    }

    func testOuterTabDragAndListInertia() throws {
        let list = app.tables["nested.长列表"]
        let outer = app.buttons["专题"]
        XCTAssertTrue(list.waitForExistence(timeout: 8))
        let expanded = outer.frame.midY
        let window = app.windows.firstMatch
        let height = window.frame.height
        let start = outer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.06,
            thenDragTo: start.withOffset(CGVector(dx: 0, dy: -height * 0.07)),
            withVelocity: .slow,
            thenHoldForDuration: 0.2
        )
        XCTAssertLessThan(outer.frame.midY, expanded - 15)

        func position() throws -> Double {
            let data = try XCTUnwrap((list.value as? String)?.data(using: .utf8))
            let values = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Double])
            return try XCTUnwrap(values["position"])
        }
        let before = try position()
        let touch = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        let distance = height * 0.22
        touch.press(
            forDuration: 0.05,
            thenDragTo: touch.withOffset(CGVector(dx: 0, dy: -distance)),
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        // 松手后的正文位移超过手指行程，验证跨过吸顶点后仍有原生减速。
        XCTAssertGreaterThan(try position() - before, distance + 15)
        XCTAssertLessThan(outer.frame.midY, expanded - 70)
    }

    func testHorizontalEdges() {
        checkHorizontalEdges(rtl: false)
    }

    func testHorizontalEdgesRTL() {
        checkHorizontalEdges(rtl: true)
    }

    private func checkHorizontalEdges(rtl: Bool) {
        XCTAssertTrue(app.buttons["长列表"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.buttons["专题"].frame.midX > app.buttons["其他"].frame.midX, rtl)
        XCTAssertEqual(app.buttons["长列表"].frame.midX > app.buttons["短列表"].frame.midX, rtl)
        let window = app.windows.firstMatch
        let frame = window.frame
        print("双层横滑窗口 \(frame.size)，RTL=\(rtl)")

        func selectedViewport(_ title: String) -> CGRect {
            let tab = app.buttons[title]
            let page = app.tables["nested." + title]
            let committed = NSPredicate { _, _ in
                guard tab.exists, tab.isSelected, page.exists else {
                    return false
                }
                let visible = page.frame.intersection(frame)
                return visible.width >= frame.width - 1 && visible.height > 0
            }
            XCTAssertEqual(
                XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: committed, object: nil)], timeout: 6),
                .completed,
                "等待「\(title)」标签选中且列表完整进入窗口时超时，列表 \(page.frame)，窗口 \(frame)"
            )
            return page.frame.intersection(frame)
        }

        func turnPage(_ viewport: CGRect, towardsRight: Bool) {
            // 按窗口内的可见页宽跨过中点，避免短甩依赖松手速度。
            let origin = window.coordinate(withNormalizedOffset: .zero)
            let y = viewport.minY - frame.minY + viewport.height * 0.65
            let left = origin.withOffset(CGVector(dx: viewport.minX - frame.minX + viewport.width * 0.15, dy: y))
            let right = origin.withOffset(CGVector(dx: viewport.maxX - frame.minX - viewport.width * 0.15, dy: y))
            (towardsRight ? left : right).press(
                forDuration: 0.05,
                thenDragTo: towardsRight ? right : left,
                withVelocity: .slow,
                thenHoldForDuration: 0.2
            )
        }

        for title in ["长列表", "短列表", "空列表"] {
            let viewport = selectedViewport(title)
            XCTAssertTrue(app.buttons["专题"].isSelected)
            turnPage(viewport, towardsRight: rtl)
        }
        turnPage(selectedViewport("其他"), towardsRight: !rtl)
        _ = selectedViewport("空列表")
        XCTAssertTrue(app.buttons["专题"].isSelected)
    }
}
