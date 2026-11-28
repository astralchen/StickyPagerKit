import XCTest

@MainActor
final class TabPageUITests: XCTestCase {
    private func launch(nested: Bool, rtl: Bool = false, arguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        if rtl {
            app.launchArguments = ["--rtl"]
        }
        app.launchArguments += arguments
        app.launch()
        app.buttons[nested ? "demo.tabPage.nested" : "demo.tabPage.single"].tap()
        return app
    }

    private func choose(_ value: String, in app: XCUIApplication, menu: String? = nil) {
        app.buttons["设置"].tap()
        if let menu {
            app.buttons[menu].tap()
        }
        app.buttons[value].tap()
    }

    private func checkSelected(_ name: String, in app: XCUIApplication) {
        let selected = NSPredicate(format: "exists == true AND selected == true")
        XCTAssertEqual(
            XCTWaiter
                .wait(for: [XCTNSPredicateExpectation(predicate: selected, object: app.buttons[name])], timeout: 6),
            .completed,
            app.debugDescription
        )
    }

    private func drag(_ page: XCUIElement, right: Bool, fraction: CGFloat = 0.72) {
        let dx = right ? (1 - fraction) / 2 : (1 + fraction) / 2
        let start = page.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.60))
        let end = page.coordinate(withNormalizedOffset: CGVector(dx: 1 - dx, dy: 0.60))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.25)
    }

    /// 滚动真实标签栏，使复用列表里的屏外按钮进入可点击区域。
    private func tapTab(_ title: String, in bar: XCUIElement, swipeLeft: Bool) {
        let button = bar.buttons[title]
        for _ in 0 ..< 12 {
            if button.exists {
                let visible = button.frame.intersection(bar.frame)
                if visible.width >= min(30, button.frame.width), visible.height > 0 {
                    bar.coordinate(withNormalizedOffset: .zero)
                        .withOffset(CGVector(dx: visible.midX - bar.frame.minX, dy: visible.midY - bar.frame.minY))
                        .tap()
                    return
                }
            }
            let start = bar.coordinate(withNormalizedOffset: CGVector(dx: swipeLeft ? 0.85 : 0.15, dy: 0.5))
            let end = bar.coordinate(withNormalizedOffset: CGVector(dx: swipeLeft ? 0.15 : 0.85, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTFail("标签未进入可见区域：\(title)")
    }

    func testStandardAsyncAndCompositionalContent() throws {
        let app = launch(nested: false, arguments: ["--window-regression"])
        let bars = app.collectionViews.matching(identifier: "tabBar.collection").allElementsBoundByIndex
        guard let top = bars.min(by: { $0.frame.minY < $1.frame.minY }) else {
            return XCTFail("缺少顶部标签栏")
        }
        tapTab("异步页", in: top, swipeLeft: true)
        checkSelected("异步页", in: app)
        for _ in 0 ..< 2 {
            app.buttons["demo.replaceScroll"].tap()
            XCTAssertEqual(app.scrollViews.matching(identifier: "demo.asyncScroll").count, 1)
        }
        tapTab("收藏", in: top, swipeLeft: true)
        checkSelected("收藏", in: app)
        tapTab("组合布局", in: top, swipeLeft: true)
        checkSelected("前往组合布局", in: app)
        let collection = app.collectionViews["demo.compositional"]
        let first = collection.cells["demo.compositional.0.0"]
        XCTAssertTrue(first.isHittable)
        func offset(_ key: String) throws -> Double {
            let value = try XCTUnwrap(collection.value as? String)
            let offsets = try JSONDecoder().decode([String: Double].self, from: Data(value.utf8))
            return try XCTUnwrap(offsets[key])
        }
        let startX = try offset("continuous")
        first.swipeLeft()
        XCTAssertGreaterThan(try offset("continuous"), startX + 20)
        let startY = try offset("position")
        collection.swipeUp()
        XCTAssertGreaterThan(try offset("position"), startY + 20)
        checkSelected("前往组合布局", in: app)
    }

    func testSystemTabContainerPreservesBothPages() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.buttons["demo.openSystemContainer"].tap()
        func systemTab(_ identifier: String, title: String) -> XCUIElement {
            let elements = app.descendants(matching: .any)
            let tab = elements.matching(identifier: identifier).firstMatch
            return tab.exists ? tab : elements.matching(identifier: title).firstMatch
        }
        let single = systemTab("demo.systemTab.single", title: "标签分页")
        let nested = systemTab("demo.systemTab.nested", title: "嵌套分页")
        single.tap()
        app.buttons["前往短列表"].tap()
        checkSelected("短列表", in: app)
        let bottom = app.buttons["前往短列表"]
        XCTAssertFalse(bottom.frame.intersects(single.frame))
        nested.tap()
        app.buttons["A 短列表"].tap()
        checkSelected("A 短列表", in: app)
        single.tap()
        checkSelected("短列表", in: app)
        nested.tap()
        checkSelected("A 短列表", in: app)
        app.buttons["demo.systemContainer.close"].tap()
        XCTAssertTrue(app.buttons["demo.openSystemContainer"].waitForExistence(timeout: 6))
    }

    private func checkFirstShortRow(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let list = app.tables["tabpage.single.1"]
        let first = list.cells.element(boundBy: 0)
        XCTAssertTrue(first.exists, file: file, line: line)
        let rowTop = first.frame.minY
        let barBottom = app.buttons["短列表"].frame.maxY
        print("短列表首行 y=\(rowTop)，顶部栏底边 y=\(barBottom)")
        XCTAssertEqual(rowTop, barBottom, accuracy: 1, file: file, line: line)
    }

    private func checkIncomingRow(in app: XCUIApplication, slowDrag: Bool) throws {
        let trace = try XCTUnwrap(app.buttons["设置"].value as? String)
        let metrics = trace.split(separator: ",").compactMap { Double($0) }
        guard metrics.count == 4 else {
            XCTFail("缺少入屏帧采样：\(trace)")
            return
        }
        print("短列表入屏采样（帧数、最小和最大可见比例、首行最大纵向偏差）\(metrics)")
        XCTAssertGreaterThan(metrics[0], 0)
        XCTAssertLessThanOrEqual(metrics[3], 1)
        if slowDrag {
            XCTAssertGreaterThan(metrics[0], 2)
            XCTAssertLessThan(metrics[1], 0.35)
            XCTAssertGreaterThan(metrics[2], 0.65)
        }
    }

    func testShortListFirstCellBelowTopBar() throws {
        let app = launch(nested: false, arguments: ["--tab-page-first-row"])
        // 先通过底栏选中，再访问其他三页淘汰短列表，最后从顶栏重建。
        for name in ["前往短列表", "普通页", "回弹", "长列表", "短列表"] {
            app.buttons[name].tap()
            checkSelected(name.replacingOccurrences(of: "前往", with: ""), in: app)
            if name.hasSuffix("短列表") {
                checkFirstShortRow(in: app)
                try checkIncomingRow(in: app, slowDrag: false)
            }
        }
    }

    func testSwipingToShortListKeepsFirstCellBelowBar() throws {
        let app = launch(nested: false, arguments: ["--tab-page-first-row"])
        let long = app.tables["tabpage.single.0"]
        long.swipeUp()
        drag(long, right: false)
        checkSelected("短列表", in: app)
        checkFirstShortRow(in: app)
        try checkIncomingRow(in: app, slowDrag: true)
        app.tables["tabpage.single.1"].swipeUp()
        checkFirstShortRow(in: app)
    }

    func testSingleLocationsAndDirection() {
        let app = launch(nested: false)
        app.buttons["前往短列表"].tap()
        checkSelected("短列表", in: app)
        for location in ["底部", "自定义铺满", "自定义约束", "导航标题", "顶部"] {
            choose(location, in: app)
            checkSelected("短列表", in: app)
            XCTAssertTrue(app.buttons["短列表"].isHittable)
        }
        choose("RTL", in: app, menu: "分页方向")
        XCTAssertGreaterThan(app.buttons["长列表"].frame.midX, app.buttons["短列表"].frame.midX)
        checkSelected("前往短列表", in: app)
    }

    func testChildScrollViewOwnsPullDownBounce() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--tab-page-bounce-probe", "--paging-trace"]
        app.launch()
        app.buttons["demo.tabPage.single"].tap()
        app.buttons["回弹"].tap()
        try verifyPullDown(in: app, selected: "回弹")
    }

    func testSystemNestedPullDownOnlyMovesCurrentInnerPage() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--tab-page-bounce-probe", "--paging-trace"]
        app.launch()
        app.buttons["demo.openSystemContainer"].tap()
        app.descendants(matching: .any).matching(identifier: "demo.systemTab.nested").firstMatch.tap()

        // 先访问两个专题，让另一专题的回弹页和同专题的长列表都在缓存内。
        for topic in ["A", "B"] {
            app.buttons["专题 " + topic].tap()
            checkSelected(topic + " 长列表", in: app)
            let list = app.tables["tabpage." + topic + ".0"]
            list.swipeUp()
            app.buttons[topic + " 回弹"].tap()
            checkSelected(topic + " 回弹", in: app)
        }
        for topic in ["B", "A"] {
            app.buttons["专题 " + topic].tap()
            checkSelected(topic + " 回弹", in: app)
            try verifyPullDown(in: app, selected: topic + " 回弹", topic: topic)
        }
        app.buttons["专题 B"].tap()
        checkSelected("B 回弹", in: app)
        XCTAssertEqual(app.switches["tabpage.bounce.toggle"].value as? String, "0")
    }

    private func verifyPullDown(in app: XCUIApplication, selected: String, topic: String? = nil) throws {
        let scroll = app.scrollViews["tabpage.bounce.scroll"]
        let label = app.staticTexts["tabpage.bounce.metrics"]
        let toggle = app.switches["tabpage.bounce.toggle"]
        XCTAssertTrue(scroll.isHittable)
        func metrics() throws -> [String: Double] {
            let raw = try XCTUnwrap(label.value as? String)
            return try JSONDecoder().decode([String: Double].self, from: Data(raw.utf8))
        }
        for drag in 1 ... 2 {
            if drag == 2 {
                toggle.tap()
            }
            XCTAssertEqual(toggle.value as? String, drag == 1 ? "1" : "0")
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
            let atRest = NSPredicate { _, _ in
                guard let sample = try? metrics() else {
                    return false
                }
                return sample["drags"] == Double(drag) && abs(sample["position"] ?? .infinity) < 1
            }
            XCTAssertEqual(
                XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: atRest, object: nil)], timeout: 6),
                .completed
            )
            let sample = try metrics()
            print("子页下拉回弹，\(selected)，第 \(drag) 次拖动：\(sample)")
            let peak = try XCTUnwrap(sample["peak"])
            XCTAssertGreaterThan(try XCTUnwrap(sample["travel"]), scroll.frame.height * 0.3)
            if drag == 1 {
                XCTAssertGreaterThan(peak, 25)
            } else {
                XCTAssertLessThan(peak, 1)
            }
            if let topic {
                XCTAssertEqual(sample["anchors"], 6)
                for key in ["innerBar", "outerBar", "systemBar", "sibling", "otherTopic"] {
                    XCTAssertLessThan(try XCTUnwrap(sample[key]), 1, key)
                }
                XCTAssertGreaterThanOrEqual(try XCTUnwrap(sample["siblingCount"]), 1)
                XCTAssertGreaterThanOrEqual(try XCTUnwrap(sample["otherTopicCount"]), 2)
                XCTAssertGreaterThan(try XCTUnwrap(sample["siblingStart"]), 25)
                XCTAssertGreaterThan(try XCTUnwrap(sample["otherTopicStart"]), 25)
                checkSelected("专题 " + topic, in: app)
            } else {
                XCTAssertEqual(sample["anchors"], 4)
            }
            XCTAssertLessThan(try XCTUnwrap(sample["movement"]), 1)
            checkSelected(selected, in: app)
        }
    }

    func testNestedSharedTitleAndCancelledDrag() {
        checkNested(rtl: false)
    }

    func testNestedSharedTitleAndCancelledDragRTL() {
        checkNested(rtl: true)
    }

    func testMixedContainersSelectVisibleList() {
        let app = launch(nested: true)
        for mode in ["外层粘性 Header", "内层粘性 Header"] {
            choose(mode, in: app)
            app.buttons["专题 B"].tap()
            checkSelected("专题 B", in: app)
            let innerItem = app.buttons["B 短列表"]
            XCTAssertTrue(innerItem.isHittable)
            let window = app.windows.firstMatch
            let center = innerItem.frame
            window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: center.midX - window.frame.minX, dy: center.midY - window.frame.minY))
                .tap()
            checkSelected("B 短列表", in: app)
            let shortList = app.tables["tabpage.B.1"]
            XCTAssertTrue(shortList.isHittable)
            let outerBar = app.buttons["专题 B"]
            let originalTop = outerBar.frame.minY
            let start = shortList.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            let end = shortList.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
            if mode == "外层粘性 Header" {
                XCTAssertLessThan(outerBar.frame.minY, originalTop - 8)
            } else {
                XCTAssertEqual(outerBar.frame.minY, originalTop, accuracy: 1)
            }
        }
    }

    func testOppositeDirectionsAndPhysicalHandoff() {
        let app = launch(nested: true)
        for outerRTL in [false, true] {
            choose(outerRTL ? "RTL" : "LTR", in: app, menu: "分页方向")
            choose(outerRTL ? "LTR" : "RTL", in: app, menu: "内层方向")
            app.buttons["专题 A"].tap()
            app.buttons["A 长列表"].tap()
            let a = app.buttons["专题 A"], b = app.buttons["专题 B"]
            XCTAssertEqual(a.frame.midX > b.frame.midX, outerRTL)
            drag(app.tables["tabpage.A.0"], right: !outerRTL)
            checkSelected("A 短列表", in: app)
            checkSelected("专题 A", in: app)
            app.buttons["A 长列表"].tap()
            drag(app.tables["tabpage.A.0"], right: outerRTL)
            checkSelected("专题 B", in: app)
        }
    }

    func testNavigationTitleResizesAndReturns() {
        let app = launch(nested: false)
        choose("导航标题", in: app)
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let title = app.buttons["短列表"]
        XCTAssertTrue(title.waitForExistence(timeout: 6))
        title.tap()
        checkSelected("前往短列表", in: app)
        XCTAssertTrue(app.buttons["设置"].isHittable)
        let window = app.windows.firstMatch
        let edge = window.coordinate(withNormalizedOffset: CGVector(dx: 1 / window.frame.width, dy: 0.55))
        let destination = window.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.55))
        edge.press(forDuration: 0.05, thenDragTo: destination)
        XCTAssertTrue(app.buttons["demo.tabPage.single"].waitForExistence(timeout: 6))
    }

    private func checkNested(rtl: Bool) {
        let app = launch(nested: true, rtl: rtl)
        let innerBar = app.navigationBars.firstMatch.collectionViews["tabBar.collection"]
        tapTab("A 空列表", in: innerBar, swipeLeft: !rtl)
        checkSelected("A 空列表", in: app)
        let page = app.tables["tabpage.A.2"]
        drag(page, right: rtl, fraction: 0.12)
        checkSelected("专题 A", in: app)
        checkSelected("A 空列表", in: app)
        drag(page, right: rtl)
        checkSelected("专题 B", in: app)
        app.buttons["B 短列表"].tap()
        checkSelected("B 短列表", in: app)
        XCTAssertTrue(app.tables["tabpage.B.1"].isHittable)
        app.buttons["专题 A"].tap()
        checkSelected("A 空列表", in: app)
    }
}
