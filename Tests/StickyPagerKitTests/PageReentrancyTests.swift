import XCTest
import UIKit
@testable import StickyPagerKit

/// 这些用例验证同步回调边界；直接驱动的 pan／分页状态不代表真实触摸验证。
@MainActor
final class PageReentrancyTests: XCTestCase {
    private var window: UIWindow?
    private var source: ReentrantSource!
    private var pager: PageViewController!
    private var recorder: ReentrantDelegate!

    override func tearDown() async throws {
        source?.onCreate = nil
        recorder?.onSelect = nil
        window?.closeForTesting()
        window?.rootViewController = nil
        window = nil; pager = nil; source = nil; recorder = nil
    }

    private func mount(rtl: Bool = false, capacity: Int = 3) {
        source?.onCreate = nil
        recorder?.onSelect = nil
        window?.closeForTesting()
        window?.rootViewController = nil
        source = ReentrantSource()
        pager = PageViewController()
        pager.dataSource = source
        pager.headerView = UIView()
        pager.layout = PageLayout(headerHeight: 240, minimumHeaderHeight: 40)
        pager.maximumCachedPageCount = capacity
        pager.view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
        pager.reloadData()
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        self.window = window
        window.rootViewController = pager
        window.showForTesting()
        pager.view.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
        pager.layout.headerHeight = 240 + pager.view.safeAreaInsets.top
        recorder = ReentrantDelegate()
        pager.delegate = recorder
    }

    func testDelegateBalancesTransitionsAndReportsAcceptedSnapshots() {
        mount()
        let events = PagingDelegate()
        pager.delegate = events
        pager.reloadData()
        pager.tabBar.requestSelection(of: pager.tabBar.items[1])
        source.ids = [7, 7]
        pager.reloadData()
        XCTAssertEqual(events.events, [.reload(0), .will(1, .forward, true)])
        source.ids = [0, 1, 2, 3]
        pager.setSelectedIndex(3, animated: true)
        pager.setSelectedIndex(3, animated: false)
        pager.setSelectedIndex(2, animated: false)
        XCTAssertEqual(events.events.suffix(5), [
            .cancel(1, 0),
            .will(3, .forward, false),
            .did(3, .forward, false),
            .will(2, .reverse, false),
            .did(2, .reverse, false)
        ])
        let previousPage = pager.selectedViewController
        pager.setSelectedIndex(1, animated: true)
        source.ids = [2, 1]
        pager.reloadData()
        XCTAssertTrue(pager.selectedViewController === previousPage)
        source.ids = []
        pager.reloadData()
        XCTAssertEqual(events.events.suffix(4), [.will(1, .reverse, true), .cancel(1, 2), .reload(0), .reload(nil)])
    }

    func testDelegateProgressReportsLogicalMovementAndDragCancellation() {
        for rtl in [false, true] {
            mount(rtl: rtl)
            let events = PagingDelegate()
            pager.delegate = events
            let scroll = pager.pagingView
            let origin = scroll.contentOffset.x
            let step = scroll.bounds.width * (rtl ? -1 : 1)
            pager.scrollViewWillBeginDragging(scroll)
            let samples: [(CGFloat, PageViewController.NavigationDirection)] = [
                (0.5, .forward),
                (0.25, .reverse),
                (0, .reverse)
            ]
            for (fraction, direction) in samples {
                events.positions.removeAll()
                scroll.contentOffset.x = origin + fraction * step
                // UIKit 将偏移按物理像素取整，代理应回报滚动视图实际到达的位置。
                let position = pager.selection.logicalPosition()
                XCTAssertEqual(position, fraction, accuracy: 1 / abs(step))
                XCTAssertTrue(
                    events.positions.contains(.init(position: position, direction: direction, animated: false)),
                    "位置 \(position)，回调 \(events.positions)"
                )
            }
            pager.scrollViewDidEndDragging(scroll, willDecelerate: false)
            XCTAssertEqual(events.events, [.will(1, .forward, false), .cancel(1, 0)])
            XCTAssertEqual(pager.selectedIndex, 0)

            events.events.removeAll()
            events.positions.removeAll()
            pager.setSelectedIndex(1, animated: true)
            scroll.contentOffset.x = origin + 0.5 * step
            scroll.contentOffset.x = origin + step
            pager.scrollViewDidEndScrollingAnimation(scroll)
            XCTAssertTrue(events.positions.contains(.init(position: 0.5, direction: .forward, animated: true)))
            XCTAssertEqual(events.events, [.will(1, .forward, true), .did(1, .forward, true)])
        }
    }

    func testDelegateCanReplaceSelectionFromWillScroll() {
        mount()
        let events = PagingDelegate()
        pager.delegate = events
        events.onWill = { pager, index in
            if index == 1 {
                pager.setSelectedIndex(2, animated: false)
            }
        }
        pager.setSelectedIndex(1, animated: true)
        pager.scrollViewDidEndScrollingAnimation(pager.pagingView)
        XCTAssertEqual(events.events, [
            .will(1, .forward, true),
            .cancel(1, 0),
            .will(2, .forward, false),
            .did(2, .forward, false)
        ])
        assertSelection(2)
    }

    func testFirstMountedLayoutDiscoversListCreatedDuringLayout() throws {
        let source = ReentrantSource()
        let pager = PageViewController()
        source.onCreate = { _, page in
            page.loadViewIfNeeded()
            page.scroll.removeFromSuperview()
            page.onLayout = { [weak page] in
                guard let page else {
                    return
                }
                page.onLayout = nil
                page.view.addSubview(page.scroll)
            }
        }
        pager.dataSource = source
        pager.reloadData()
        XCTAssertNil(pager.currentScrollView)

        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = pager
        window.showForTesting()
        defer { window.closeForTesting() }
        let page = try XCTUnwrap(pager.currentRecord?.controller as? ReentrantPage)
        XCTAssertTrue(pager.currentScrollView === page.scroll)
    }

    private func assertSelection(_ id: Int?, file: StaticString = #filePath, line: UInt = #line) {
        let index = id.flatMap { source.ids.firstIndex(of: $0) }
        XCTAssertEqual(pager.selectedIndex, index, file: file, line: line)
        XCTAssertEqual(pager.tabBar.selectedIndex, index, file: file, line: line)
        let rtl = pager.view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let physical = index.map { rtl ? source.ids.count - 1 - $0 : $0 } ?? 0
        XCTAssertEqual(
            pager.pagingView.contentOffset.x,
            CGFloat(physical) * pager.pagingView.bounds.width,
            accuracy: 0.01,
            file: file,
            line: line
        )
        XCTAssertEqual(
            Set(pager.children.map(ObjectIdentifier.init)),
            Set(pager.records.values.map { ObjectIdentifier($0.controller) }),
            file: file,
            line: line
        )
    }

    private func assertBalanced(_ page: ReentrantPage, file: StaticString = #filePath, line: UInt = #line) {
        for phase in ["Appear", "Disappear"] {
            XCTAssertEqual(
                page.events.filter { $0 == "will" + phase }.count,
                page.events.filter { $0 == "did" + phase }.count,
                file: file,
                line: line
            )
        }
    }

    private func cacheCollapsedPageBeforeExpandingHeader() -> ReentrantPage {
        mount()
        let target = pager.currentRecord!.controller as! ReentrantPage
        target.scroll.contentOffset.y = 400 - target.scroll.adjustedContentInset.top
        pager.setSelectedIndex(1, animated: false)
        let current = pager.currentScrollView!
        current.contentOffset.y = -current.adjustedContentInset.top
        pager.view.layoutIfNeeded()
        return target
    }

    func testCandidateSurvivesCacheLimitChangeDuringSelectionLayout() {
        let target = cacheCollapsedPageBeforeExpandingHeader()
        pager.hidesChildScrollIndicatorsDuringPaging = true
        var reducedLimit = false
        target.onLayout = { [unowned self] in
            guard pager.selection.isPaging, !reducedLimit else {
                return
            }
            reducedLimit = true
            pager.maximumCachedPageCount = 1
        }
        pager.setSelectedIndex(0, animated: false)
        target.onLayout = nil
        XCTAssertTrue(reducedLimit)
        assertSelection(0)
        XCTAssertEqual(pager.records.count, 1)
        XCTAssertFalse(pager.selection.isPaging)
        XCTAssertTrue(target.scroll.showsVerticalScrollIndicator)
        target.scroll.contentOffset.y = 65 - target.scroll.adjustedContentInset.top
        XCTAssertEqual(pager.collapseOffset, 65, accuracy: 0.01)
    }

    func testInsetReentrantRequestsPrepareCachedGeometryBeforeAppearance() {
        for reload in [false, true] {
            let target = cacheCollapsedPageBeforeExpandingHeader()
            let appeared = expectation(description: "完成布局后交付 appearance")
            var insideSetter = false
            target.onEvent = { [unowned self] event in
                guard event == "willAppear" else {
                    return
                }
                XCTAssertFalse(insideSetter)
                XCTAssertEqual(
                    target.view.convert(target.view.bounds, to: pager.view).minY,
                    pager.tabBar.frame.minY,
                    accuracy: 0.01
                )
                XCTAssertEqual(
                    target.scroll.contentOffset.y + target.scroll.adjustedContentInset.top,
                    0,
                    accuracy: 0.01
                )
                appeared.fulfill()
            }
            target.scroll.onInset = { [unowned self] in
                target.scroll.onInset = nil
                XCTAssertTrue(pager.records[0]?.binding?.isLayoutBusy == true, "目标列表正在写入 inset")
                insideSetter = true
                defer { insideSetter = false }
                if reload {
                    source.ids = [0]
                    pager.reloadData()
                } else {
                    pager.setSelectedIndex(0, animated: false)
                }
            }
            target.scroll.contentInset.left = 11
            wait(for: [appeared], timeout: 2)
            target.onEvent = nil
            assertSelection(0)
            XCTAssertEqual(target.scroll.contentInset.left, 11)
        }
    }

    func testNewSelectionSupersedesCachedPageWaitingForInsetSetter() {
        let target = cacheCollapsedPageBeforeExpandingHeader()
        let previousEvents = target.events
        recorder.selected.removeAll()
        target.scroll.onInset = { [unowned self] in
            target.scroll.onInset = nil
            pager.setSelectedIndex(0, animated: false)
            pager.setSelectedIndex(2, animated: false)
        }
        target.scroll.contentInset.left = 13
        // 已排队的布局完成通知也必须丢弃被取代的请求。
        let drained = expectation(description: "已处理 inset 完成通知")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 2)
        assertSelection(2)
        XCTAssertEqual(target.events, previousEvents)
        XCTAssertEqual(recorder.selected, [2])
        XCTAssertEqual(target.scroll.contentInset.left, 13)
    }

    func testUnloadedContainerCanBeReleased() {
        weak var released: PageViewController?
        autoreleasepool {
            let container = PageViewController()
            released = container
            XCTAssertFalse(container.isViewLoaded)
        }
        XCTAssertNil(released)
    }

    func testContainerReleaseAfterHeaderInertiaRestoresBusinessScroll() {
        weak var released: PageViewController?
        var scroll: UIScrollView!
        // UIKit 的挂载／卸载会产生 autoreleased 引用；与既有释放测试使用同一边界。
        autoreleasepool {
            mount()
            released = pager
            scroll = pager.currentScrollView!
            let pan = ReentrantPan()
            pan.send(pager, state: .began)
            pan.send(pager, state: .changed, y: -80)
            pan.send(pager, state: .ended, y: -80)
            window?.closeForTesting()
            window?.rootViewController = nil
            pager = nil
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        XCTAssertNil(released)
        XCTAssertEqual(scroll.contentInset.top, 0, accuracy: 0.01)
        let position = scroll.contentOffset
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        XCTAssertEqual(scroll.contentOffset, position, "容器释放后不再由旧 displayLink 写入正文")
    }

    func testContainerDroppedOnBackgroundQueueRestoresRetainedPage() {
        let queue = DispatchQueue(label: "StickyPagerKitTests.release")
        queue.suspend()
        weak var released: PageViewController?
        var page: ReentrantPage!
        autoreleasepool {
            mount()
            released = pager
            page = pager.currentRecord!.controller as? ReentrantPage
            XCTAssertGreaterThan(page.additionalSafeAreaInsets.top, 0)
            XCTAssertGreaterThan(page.scroll.contentInset.top, 0)
            queue.async { [owner = pager!] in withExtendedLifetime(owner) {} }
            window?.closeForTesting()
            window?.rootViewController = nil
            pager = nil
        }
        let finished = expectation(description: "后台队列释放容器并交回主线程清理")
        queue.async { DispatchQueue.main.async { finished.fulfill() } }
        queue.resume()
        wait(for: [finished], timeout: 5)
        XCTAssertNil(released)
        XCTAssertEqual(page.additionalSafeAreaInsets, .zero)
        XCTAssertEqual(page.scroll.contentInset, .zero)
    }

    func testAppearanceQueuesSnapshotThenSelectionUsingStableIdentity() {
        for rtl in [false, true] {
            mount(rtl: rtl, capacity: 1)
            let source = source!, pager = pager!
            source.onCreate = { id, page in
                guard id == 1 else {
                    return
                }
                page.onEvent = { event in
                    guard event == "willAppear" else {
                        return
                    }
                    page.onEvent = nil
                    source.onCreate = nil
                    source.ids = [2, 0, 3, 1]
                    pager.reloadData()
                    // 回调尚未退出，索引 2 指向旧快照中的标识 2。
                    pager.setSelectedIndex(2, animated: false)
                }
            }
            pager.setSelectedIndex(1, animated: false)
            assertSelection(2)
            XCTAssertEqual(recorder.selected, [1, 0], "重排后的旧选中页先通知索引变化，再提交排队的标识 2")
            XCTAssertEqual(pager.records.count, 1)
            for record in pager.records.values {
                assertBalanced(record.controller as! ReentrantPage)
            }
        }
    }

    func testMountReloadCancelsOldSelectionAcrossSnapshotChanges() {
        for rtl in [false, true] {
            for target in [1, 2] {
                for replacement in [[0, target], [target, 0, 3], [0], []] {
                    mount(rtl: rtl)
                    let source = source!, pager = pager!
                    source.onCreate = { _, page in
                        page.onMount = {
                            page.onMount = nil
                            source.ids = replacement
                            pager.reloadData()
                        }
                    }
                    pager.setSelectedIndex(target, animated: target == 1)
                    assertSelection(replacement.isEmpty ? nil : 0)
                    XCTAssertTrue(recorder.selected.allSatisfy { replacement[$0] == 0 })
                    for record in pager.records.values {
                        assertBalanced(record.controller as! ReentrantPage)
                    }
                }
            }
        }
    }

    func testVisiblePageLoadingStopsAfterSnapshotRemoval() {
        mount()
        let source = source!, pager = pager!
        source.onCreate = { _, page in
            page.onMount = {
                page.onMount = nil
                source.ids = []
                pager.reloadData()
            }
        }
        pager.pagingView.contentOffset.x = pager.pagingView.bounds.width * 0.6
        assertSelection(nil)
        XCTAssertTrue(pager.records.isEmpty)
        XCTAssertTrue(recorder.selected.isEmpty)
    }

    func testRejectedSnapshotDoesNotCancelPendingTransition() {
        mount()
        pager.setSelectedIndex(1, animated: true)
        source.ids = [7, 7]
        pager.reloadData()
        source.ids = [0, 1, 2, 3]
        pager.pagingView.setContentOffset(CGPoint(x: pager.pagingView.bounds.width, y: 0), animated: false)
        pager.scrollViewDidEndScrollingAnimation(pager.pagingView)
        assertSelection(1)
        XCTAssertEqual(recorder.selected, [1])
    }

    func testFactoryRemovalNeverAttachesDeletedController() {
        for ids in [[0], []] {
            mount()
            let source = source!, pager = pager!
            weak var removed: ReentrantPage?
            source.onCreate = { _, page in
                removed = page
                source.ids = ids
                pager.reloadData()
            }
            pager.rediscoverScrollView(forPageAt: 2)
            XCTAssertNil(pager.records[2])
            XCTAssertNil(removed)
            assertSelection(ids.isEmpty ? nil : 0)
        }
    }

    func testRecursiveFactorySelectionCreatesOneControllerAndCommitsLatestRequest() {
        mount(capacity: 1)
        let source = source!, pager = pager!
        source.onCreate = { id, _ in
            source.onCreate = nil
            pager.rediscoverScrollView(forPageAt: id)
            pager.setSelectedIndex(id, animated: false)
        }
        pager.setSelectedIndex(2, animated: false)
        assertSelection(2)
        XCTAssertEqual(source.created.filter { $0 == 2 }.count, 1)
        XCTAssertEqual(recorder.selected, [2])
        XCTAssertEqual(pager.records.count, 1)
    }

    func testAppearanceReentrantSelectionWinsWithoutDuplicateCommit() {
        for rtl in [false, true] {
            for event in ["willAppear", "didAppear", "didDisappear"] {
                mount(rtl: rtl, capacity: 1)
                let pager = pager!
                let old = pager.records[0]!.controller as! ReentrantPage
                var incoming: ReentrantPage?
                let callback: (String) -> Void = { observed in
                    guard observed == event else {
                        return
                    }
                    old.onEvent = nil
                    incoming?.onEvent = nil
                    pager.setSelectedIndex(3, animated: false)
                    pager.setSelectedIndex(2, animated: false)
                }
                if event == "didDisappear" {
                    old.onEvent = callback
                }
                source.onCreate = { id, page in
                    guard id == 1 else {
                        return
                    }
                    incoming = page
                    if event != "didDisappear" {
                        page.onEvent = callback
                    }
                }
                pager.setSelectedIndex(1, animated: false)
                assertSelection(2)
                XCTAssertEqual(recorder.selected, [2])
                assertBalanced(old)
                if let incoming {
                    assertBalanced(incoming)
                }
                XCTAssertEqual(pager.records.count, 1)
                old.onEvent = nil; incoming?.onEvent = nil
            }
        }
    }

    func testAppearanceReloadClearsSnapshotBeforeOldCommit() {
        for event in ["willAppear", "didAppear", "didDisappear"] {
            mount()
            let source = source!, pager = pager!
            let old = pager.records[0]!.controller as! ReentrantPage
            var incoming: ReentrantPage?
            let callback: (String) -> Void = { observed in
                guard observed == event else {
                    return
                }
                old.onEvent = nil; incoming?.onEvent = nil
                source.ids = []
                pager.reloadData()
            }
            if event == "didDisappear" {
                old.onEvent = callback
            }
            source.onCreate = { id, page in
                guard id == 1 else {
                    return
                }
                incoming = page
                if event != "didDisappear" {
                    page.onEvent = callback
                }
            }
            pager.setSelectedIndex(1, animated: false)
            assertSelection(nil)
            XCTAssertTrue(recorder.selected.isEmpty)
            assertBalanced(old)
            if let incoming {
                assertBalanced(incoming); XCTAssertNil(incoming.parent)
            }
        }
    }

    func testCancellationAppearanceRequestSupersedesCancellingSelection() {
        mount()
        let pager = pager!
        pager.setSelectedIndex(1, animated: true)
        let incoming = pager.records[1]!.controller as! ReentrantPage
        incoming.onEvent = { event in
            guard event == "didDisappear" else {
                return
            }
            incoming.onEvent = nil
            pager.setSelectedIndex(2, animated: false)
        }
        pager.setSelectedIndex(0, animated: false)
        assertSelection(2)
        XCTAssertEqual(recorder.selected, [2])
        assertBalanced(incoming)
    }

    func testCommittedDelegateSelectionKeepsNotificationOrder() {
        mount()
        let pager = pager!
        recorder.onSelect = { index in
            if index == 1 {
                pager.setSelectedIndex(2, animated: false)
            }
        }
        pager.setSelectedIndex(1, animated: false)
        assertSelection(2)
        XCTAssertEqual(recorder.selected, [1, 2])
    }

    func testAnimationCompletionCallbackCanStartAnotherAnimatedSelection() {
        for rtl in [false, true] {
            mount(rtl: rtl)
            let pager = pager!
            let appeared = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                MainActor.assumeIsolated { pager.selection.isVisible }
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [appeared], timeout: 5), .completed)
            let pageWidth = pager.pagingView.bounds.width
            let targetX = CGFloat(rtl ? source.ids.count - 1 - 2 : 2) * pageWidth
            let committed = expectation(description: "第二段原生动画完成并提交")
            source.onCreate = { id, page in
                guard id == 2 else {
                    return
                }
                page.onEvent = { [weak pager] event in
                    guard event == "didAppear", let pager else {
                        return
                    }
                    // appearance 可同步触发容器布局，此时旧索引仍为 1，视口已经抵达目标。
                    XCTAssertEqual(pager.selectedIndex, 1)
                    XCTAssertEqual(pager.pagingView.contentOffset.x, targetX, accuracy: 0.01)
                    pager.view.setNeedsLayout()
                    pager.view.layoutIfNeeded()
                    XCTAssertEqual(pager.pagingView.contentOffset.x, targetX, accuracy: 0.01)
                }
            }
            recorder.onSelect = { index in
                if index == 1 {
                    pager.setSelectedIndex(2, animated: true)
                } else if index == 2 {
                    XCTAssertEqual(pager.pagingView.contentOffset.x, targetX, accuracy: 0.01)
                    committed.fulfill()
                }
            }
            pager.setSelectedIndex(1, animated: true)
            XCTAssertEqual(pager.selection.transitionTarget, 1)
            wait(for: [committed], timeout: 10)
            assertSelection(2)
            XCTAssertEqual(recorder.selected, [1, 2])
        }
    }

    func testChainedAnimatedRequestsBeforeAppearanceCommitImmediately() {
        mount()
        let pager = pager!
        pager.beginAppearanceTransition(false, animated: false)
        pager.endAppearanceTransition()
        pager.beginAppearanceTransition(true, animated: true)
        defer { pager.endAppearanceTransition() }
        recorder.onSelect = { index in
            if index == 1 {
                pager.setSelectedIndex(2, animated: true)
            }
        }
        pager.setSelectedIndex(1, animated: true)
        assertSelection(2)
        XCTAssertNil(pager.selection.transitionTarget)
        XCTAssertEqual(recorder.selected, [1, 2])
    }

    func testParentAppearanceCallbackQueuesSelectionUntilPairIsFinished() {
        mount()
        let pager = pager!
        pager.beginAppearanceTransition(false, animated: false)
        pager.endAppearanceTransition()
        let old = pager.records[0]!.controller as! ReentrantPage
        old.onEvent = { event in
            guard event == "didAppear" else {
                return
            }
            old.onEvent = nil
            pager.setSelectedIndex(2, animated: false)
        }
        pager.beginAppearanceTransition(true, animated: false)
        pager.endAppearanceTransition()
        assertSelection(2)
        assertBalanced(old)
        assertBalanced(pager.records[2]!.controller as! ReentrantPage)
        XCTAssertEqual(recorder.selected, [2])
    }

    func testSelectionDuringParentAppearanceRollsBackSupersededIncomingPage() {
        mount()
        let pager = pager!
        pager.beginAppearanceTransition(false, animated: false)
        pager.endAppearanceTransition()
        let old = pager.records[0]!.controller as! ReentrantPage
        pager.beginAppearanceTransition(true, animated: false)
        old.onEvent = { event in
            guard event == "didAppear" else {
                return
            }
            old.onEvent = nil
            pager.setSelectedIndex(2, animated: false)
        }
        pager.setSelectedIndex(1, animated: false)
        pager.endAppearanceTransition()
        assertSelection(2)
        XCTAssertEqual(recorder.selected, [2])
        for record in pager.records.values {
            let page = record.controller as! ReentrantPage
            assertBalanced(page)
            if record.identifier != AnyHashable(2) {
                XCTAssertEqual(
                    page.events.filter { $0 == "didAppear" }.count,
                    page.events.filter { $0 == "didDisappear" }.count
                )
            }
        }
    }

    func testHeaderOffsetCallbackCannotOverwriteNewPageHistory() {
        verifyOffsetReentry(inertia: false)
    }

    func testInertiaOffsetCallbackCannotOverwriteNewPageHistory() {
        verifyOffsetReentry(inertia: true)
    }

    private func verifyOffsetReentry(inertia: Bool) {
        for rtl in [false, true] {
            for action in 0 ..< 3 {
                mount(rtl: rtl)
                let pager = pager!
                pager.setSelectedIndex(1, animated: false)
                let second = pager.currentScrollView!
                second.contentOffset.y = 1000 - second.adjustedContentInset.top
                pager.setSelectedIndex(0, animated: false)
                let first = pager.currentScrollView as! ReentrantScrollView
                first.contentOffset.y = 500 - first.adjustedContentInset.top
                let originalBody = pager.records[0]!.binding!.position - pager.collapseOffset
                let pan = ReentrantPan()
                pan.send(pager, state: .began)
                var called = false
                var replacement: UIScrollView?
                var expectedCollapse: CGFloat = 0
                first.onOffset = {
                    first.onOffset = nil
                    called = true
                    switch action {
                    case 0: pager.setSelectedIndex(1, animated: false)
                    case 1:
                        let root = pager.records[0]!.controller.view!
                        let scroll = UIScrollView(frame: root.bounds)
                        scroll.contentSize.height = 3000
                        root.addSubview(scroll)
                        replacement = scroll
                        pager.setScrollView(scroll, forPageAt: 0)
                    default: pager.setScrollViewBinding(.unbound, forPageAt: 0)
                    }
                    expectedCollapse = pager.collapseOffset
                }
                if inertia {
                    pan.send(pager, state: .ended)
                    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
                } else {
                    pan.send(pager, state: .changed, y: -20)
                }
                XCTAssertTrue(called)
                XCTAssertEqual(pager.collapseOffset, expectedCollapse, accuracy: 0.01)
                if action == 0 {
                    assertSelection(1)
                    XCTAssertEqual(pager.records[1]!.binding!.position, 1000, accuracy: 0.01)
                    pager.setSelectedIndex(0, animated: false)
                    pager.setSelectedIndex(1, animated: false)
                    XCTAssertEqual(pager.records[1]!.binding!.position, 1000, accuracy: 0.01)
                } else {
                    if action == 2 {
                        pager.setScrollView(first, forPageAt: 0)
                    }
                    if let replacement {
                        XCTAssertTrue(pager.currentScrollView === replacement)
                    }
                    XCTAssertEqual(
                        pager.records[0]!.binding!.position - pager.collapseOffset,
                        originalBody,
                        accuracy: 0.01
                    )
                }
            }
        }
    }
}

@MainActor
private final class ReentrantSource: PageViewControllerDataSource {
    var ids = [0, 1, 2, 3]
    var created: [Int] = []
    var onCreate: ((Int, ReentrantPage) -> Void)?
    func numberOfPages(in pageViewController: PageViewController) -> Int {
        ids.count
    }

    func pageViewController(_ pageViewController: PageViewController, identifierForPageAt index: Int) -> AnyHashable {
        ids[index]
    }

    func pageViewController(
        _ pageViewController: PageViewController,
        viewControllerAt index: Int
    ) -> UIViewController {
        let id = ids[index]
        created.append(id)
        let page = ReentrantPage()
        onCreate?(id, page)
        return page
    }
}

@MainActor
private final class ReentrantPage: UIViewController {
    let scroll = ReentrantScrollView()
    var events: [String] = []
    var onEvent: ((String) -> Void)?
    var onLayout: (() -> Void)?
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        onLayout?()
    }

    var onMount: (() -> Void)?
    override func viewDidLoad() {
        super.viewDidLoad()
        scroll.frame = view.bounds
        scroll.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.contentSize = CGSize(width: 1, height: 3000)
        scroll.contentInsetAdjustmentBehavior = .never
        view.addSubview(scroll)
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        if parent != nil {
            onMount?()
        }
    }

    private func report(_ event: String) {
        events.append(event); onEvent?(event)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); report("willAppear")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated); report("didAppear")
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated); report("willDisappear")
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated); report("didDisappear")
    }
}

@MainActor
private final class ReentrantScrollView: UIScrollView {
    var onInset: (() -> Void)?
    // 保留 UIKit 的动态 setter 分派，使业务回调位于 KVO 的 prior/post 通知之间。
    override dynamic var contentInset: UIEdgeInsets {
        didSet { onInset?() }
    }

    var onOffset: (() -> Void)?
    override func setContentOffset(_ contentOffset: CGPoint, animated: Bool) {
        super.setContentOffset(contentOffset, animated: animated)
        onOffset?()
    }
}

@MainActor
private final class PagingDelegate: PageViewControllerDelegate {
    typealias Direction = PageViewController.NavigationDirection
    enum Event: Equatable {
        case will(Int, Direction, Bool)
        case did(Int, Direction, Bool)
        case cancel(Int, Int)
        case reload(Int?)
    }

    struct Sample: Equatable {
        let position: CGFloat
        let direction: Direction
        let animated: Bool
    }

    var events: [Event] = []
    var positions: [Sample] = []
    var onWill: ((PageViewController, Int) -> Void)?

    func pageViewController(
        _ pager: PageViewController,
        willScrollToPageAt index: Int,
        direction: Direction,
        animated: Bool
    ) {
        XCTAssertNotEqual(pager.selectedIndex, index)
        events.append(.will(index, direction, animated))
        onWill?(pager, index)
    }

    func pageViewController(
        _ pager: PageViewController,
        didScrollTo position: CGPoint,
        direction: Direction,
        animated: Bool
    ) {
        XCTAssertEqual(position.y, 0)
        positions.append(Sample(position: position.x, direction: direction, animated: animated))
    }

    func pageViewController(
        _ pager: PageViewController,
        didScrollToPageAt index: Int,
        direction: Direction,
        animated: Bool
    ) {
        XCTAssertEqual(pager.selectedIndex, index)
        XCTAssertEqual(pager.tabBar.selectedIndex, index)
        events.append(.did(index, direction, animated))
    }

    func pageViewController(
        _ pager: PageViewController,
        didCancelScrollToPageAt index: Int,
        returnToPageAt previousIndex: Int
    ) {
        XCTAssertEqual(pager.selectedIndex, previousIndex)
        events.append(.cancel(index, previousIndex))
    }

    func pageViewController(
        _ pager: PageViewController,
        didReloadWith page: UIViewController?,
        currentPageIndex: Int?
    ) {
        XCTAssertTrue(pager.selectedViewController === page)
        XCTAssertEqual(pager.selectedIndex, currentPageIndex)
        events.append(.reload(currentPageIndex))
    }
}

@MainActor
private final class ReentrantDelegate: PageViewControllerDelegate {
    var selected: [Int] = []
    var onSelect: ((Int) -> Void)?
    func pageViewController(_ pageViewController: PageViewController, didSelectPageAt index: Int) {
        selected.append(index)
        onSelect?(index)
    }
}

@MainActor
private final class ReentrantPan: UIPanGestureRecognizer {
    private var testState: UIGestureRecognizer.State = .possible
    private var displacement = CGPoint.zero
    override var state: UIGestureRecognizer.State {
        get { testState } set { testState = newValue }
    }

    override func translation(in view: UIView?) -> CGPoint {
        displacement
    }

    override func velocity(in view: UIView?) -> CGPoint {
        CGPoint(x: 0, y: -500)
    }

    func send(_ pager: PageViewController, state: UIGestureRecognizer.State, y: CGFloat = 0) {
        testState = state; displacement.y = y
        pager.handleHeaderPan(self)
    }
}
