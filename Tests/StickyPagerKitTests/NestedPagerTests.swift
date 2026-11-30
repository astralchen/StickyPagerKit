import UIKit
import XCTest
@testable import StickyPagerKit

@MainActor
final class NestedPagerTests: XCTestCase {
    func testAutomaticBounceUsesActualOuterHeaderEvenWithZeroCollapseRange() {
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let outer = PageViewController()
        let inner = PageViewController()
        let list = UIViewController()
        list.view = UIScrollView()
        let leaves = NestedPages([list, UIViewController()])
        let pages = NestedPages([inner])
        outer.dataSource = pages
        inner.dataSource = leaves
        window.rootViewController = outer
        window.showForTesting()
        defer { window.closeForTesting() }
        outer.reloadData()
        inner.reloadData()
        window.layoutIfNeeded()
        XCTAssertNotNil(inner.pageLayout.sharedHeader)
        XCTAssertEqual(inner.effectiveTopBounceBehavior, .page)
        outer.headerView = UIView()
        outer.layout = PageLayout(headerHeight: 80, minimumHeaderHeight: 80)
        window.layoutIfNeeded()
        XCTAssertEqual(inner.pageLayout.scrollRange, 0)
        XCTAssertEqual(inner.effectiveTopBounceBehavior, .container)
        outer.headerView = nil
        window.layoutIfNeeded()
        XCTAssertEqual(inner.effectiveTopBounceBehavior, .page)
        inner.setSelectedIndex(1, animated: false)
        XCTAssertEqual(inner.effectiveTopBounceBehavior, .container)
    }

    func testRetainedPagerReusesCachedPagesAfterLeavingOuterPager() throws {
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let outer = PageViewController()
        let inner = PageViewController()
        let nestedChild = PageViewController()
        let cached = UIViewController()
        let fresh = UIViewController()
        let scroll = UIScrollView()
        scroll.contentSize = CGSize(width: 1, height: 2500)
        cached.view = scroll
        let leaves = NestedPages([cached, nestedChild, fresh])
        let pages = NestedPages([inner, UIViewController()])
        inner.dataSource = leaves
        inner.reloadData()
        inner.setSelectedIndex(1, animated: false)
        inner.setSelectedIndex(0, animated: false)
        outer.dataSource = pages
        outer.maximumCachedPageCount = 1
        let navigation = UINavigationController(rootViewController: outer)
        window.rootViewController = navigation
        window.showForTesting()
        defer { window.closeForTesting() }
        outer.reloadData()
        window.layoutIfNeeded()
        // 侧向安全区下，分页槽位于业务根视图与挂载宿主之间。
        // 这里验证共享视口身份、直接挂载以及淘汰后的移除。
        func mountingParent(of page: UIViewController) -> UIView? {
            let parent = page.view.superview
            if let slot = parent as? PageSlotView {
                return slot.superview
            }
            return parent
        }
        let outerViewport = try XCTUnwrap(mountingParent(of: inner))
        let innerViewport = try XCTUnwrap(mountingParent(of: cached))
        XCTAssertTrue(outerViewport.superview === outer.pagingView)
        XCTAssertTrue(innerViewport.superview === inner.pagingView)
        XCTAssertTrue(mountingParent(of: nestedChild) === innerViewport)

        outer.setSelectedIndex(1, animated: false)
        XCTAssertNil(inner.parent)
        XCTAssertNil(outerViewport.superview)
        XCTAssertTrue(mountingParent(of: cached) === inner.pagingView)
        XCTAssertTrue(mountingParent(of: nestedChild) === innerViewport)

        navigation.pushViewController(inner, animated: false)
        window.layoutIfNeeded()
        scroll.contentOffset.y = 300 - scroll.adjustedContentInset.top
        inner.setSelectedIndex(2, animated: false)
        XCTAssertTrue(mountingParent(of: fresh) === inner.pagingView)
        inner.setSelectedIndex(0, animated: false)
        XCTAssertEqual(scroll.contentOffset.y + scroll.adjustedContentInset.top, 300, accuracy: 1)
        inner.maximumCachedPageCount = 1
        XCTAssertNil(nestedChild.parent)
        XCTAssertNil(innerViewport.superview)
        inner.maximumCachedPageCount = 3
        inner.setSelectedIndex(2, animated: false)

        navigation.popViewController(animated: false)
        let deadline = Date(timeIntervalSinceNow: 2)
        while (inner.parent != nil || inner.view.superview != nil), Date() < deadline {
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        guard inner.parent == nil, inner.view.superview == nil else {
            return XCTFail("导航转场结束后应释放内层分页的视图层级")
        }
        outer.setSelectedIndex(0, animated: false)
        XCTAssertTrue(inner.parent === outer)
        XCTAssertTrue(mountingParent(of: cached)?.superview === inner.pagingView)
        XCTAssertEqual(inner.selectedIndex, 2, "回挂同一实例应保留独立使用时选中的页面")
        inner.setSelectedIndex(0, animated: false)
        XCTAssertEqual(scroll.contentOffset.y + scroll.adjustedContentInset.top, 300, accuracy: 1)
    }

    func testRetainedPagerScrollsIndependentlyAfterOuterDeinit() throws {
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let inner = PageViewController()
        let leaves = NestedPages([UIViewController(), UIViewController()])
        let scroll = UIScrollView()
        scroll.contentSize = CGSize(width: 1, height: 2400)
        leaves.pages[0].view = scroll
        inner.dataSource = leaves
        let pages = NestedPages([inner])
        weak var released: PageViewController?
        autoreleasepool {
            let outer = PageViewController()
            released = outer
            outer.headerView = UIView()
            outer.layout = PageLayout(headerHeight: 200)
            outer.dataSource = pages
            window.rootViewController = outer
            window.showForTesting()
            outer.reloadData()
            inner.reloadData()
            window.layoutIfNeeded()
            XCTAssertGreaterThan(inner.pageLayout.scrollRange, 0)
            window.closeForTesting()
        }
        defer { window.closeForTesting() }
        let deadline = Date(timeIntervalSinceNow: 2)
        while released != nil, Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        guard released == nil else {
            return XCTFail("验证独立滚动前，外层分页应已释放")
        }
        let navigation = UINavigationController(rootViewController: UIViewController())
        window.rootViewController = navigation
        window.showForTesting()
        navigation.pushViewController(inner, animated: false)
        window.layoutIfNeeded()
        XCTAssertEqual(inner.pageLayout.scrollRange, 0)
        scroll.contentOffset.y = 300 - scroll.adjustedContentInset.top
        inner.setSelectedIndex(1, animated: false)
        inner.setSelectedIndex(0, animated: false)
        XCTAssertEqual(scroll.contentOffset.y + scroll.adjustedContentInset.top, 300, accuracy: 1)
    }

    func testOuterReloadCancelsForwardedHeaderDrag() throws {
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let outer = PageViewController()
        let inner = PageViewController()
        let pages = NestedPages([inner])
        let leaves = NestedPages([UIViewController()])
        let scroll = UIScrollView()
        scroll.contentSize = CGSize(width: 1, height: 2400)
        leaves.pages[0].view = scroll
        inner.dataSource = leaves
        outer.dataSource = pages
        outer.headerView = UIView()
        outer.layout = PageLayout(headerHeight: 200)
        window.rootViewController = outer
        window.showForTesting()
        defer { window.closeForTesting() }
        outer.reloadData()
        inner.reloadData()
        window.layoutIfNeeded()
        let binding = try XCTUnwrap(inner.currentRecord?.binding)
        let pan = FixturePan()
        pan.send(to: outer, state: .began)
        pan.send(to: outer, state: .changed, y: -40)
        XCTAssertEqual(outer.collapseOffset, 40, accuracy: 1)
        outer.reloadData()
        pan.send(to: outer, state: .changed, y: -300)
        XCTAssertEqual(outer.collapseOffset, 40, accuracy: 1)
        XCTAssertEqual(binding.position, 40, accuracy: 1)
        pan.send(to: outer, state: .ended, y: -300)
        pan.send(to: outer, state: .began)
        pan.send(to: outer, state: .changed, y: -20)
        XCTAssertEqual(outer.collapseOffset, 60, accuracy: 1)
        pan.send(to: outer, state: .cancelled)
    }

    func testRecreatedPagerRestoresSelectedLeafAndReadingPosition() throws {
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let outer = PageViewController()
        let pages = NestedPages([PageViewController(), UIViewController()])
        let lists = NestedPages([UIViewController(), UIViewController()])
        let long = UIScrollView()
        long.contentSize = CGSize(width: 1, height: 2200)
        lists.pages[1].view = long
        let original = try XCTUnwrap(pages.pages[0] as? PageViewController)
        original.dataSource = lists
        outer.dataSource = pages
        outer.maximumCachedPageCount = 1
        window.rootViewController = outer
        window.showForTesting()
        defer { window.closeForTesting() }
        outer.headerView = UIView()
        outer.layout = PageLayout(headerHeight: 200)
        outer.reloadData()
        original.reloadData()
        original.setSelectedIndex(1, animated: false)
        let range = outer.pageLayout.effectiveLayout.collapseRange
        long.contentOffset.y = range + 90 - long.adjustedContentInset.top
        outer.setSelectedIndex(1, animated: false)
        XCTAssertNil(original.parent)

        // 新控制器先作为空容器挂载，待业务首次提供非空快照后按标识恢复。
        let replacement = PageViewController()
        pages.pages[0] = replacement
        outer.setSelectedIndex(0, animated: false)
        replacement.reloadData()
        let newList = UIViewController()
        let scroll = UIScrollView()
        scroll.contentSize = long.contentSize
        newList.view = scroll
        let newSource = NestedPages([UIViewController(), newList])
        replacement.dataSource = newSource
        replacement.reloadData()
        XCTAssertEqual(replacement.selectedIndex, 1)
        let restored = try XCTUnwrap(replacement.currentRecord?.binding)
        XCTAssertEqual(restored.position, range + 90, accuracy: 0.5)
        XCTAssertTrue(restored.scrollView === scroll)
        outer.setScrollViewBinding(.unbound, forPageAt: 0)
        XCTAssertNil(replacement.pageLayout.sharedHeader)
        scroll.contentOffset.y = 0
        XCTAssertEqual(outer.collapseOffset, range, accuracy: 0.5)
        outer.setScrollViewBinding(.automatic, forPageAt: 0)
        scroll.contentOffset.y = 20 - scroll.adjustedContentInset.top
        XCTAssertEqual(outer.collapseOffset, 20, accuracy: 0.5)

        // 新容器在收到数据前再次被淘汰，独立加载和切页后的选择也应随同一实例回挂。
        outer.setSelectedIndex(1, animated: false)
        let delayed = PageViewController()
        pages.pages[0] = delayed
        outer.setSelectedIndex(0, animated: false)
        outer.setSelectedIndex(1, animated: false)
        let delayedPages = NestedPages([UIViewController(), UIViewController()])
        delayed.dataSource = delayedPages
        delayed.reloadData()
        XCTAssertEqual(delayed.selectedIndex, 1)
        delayed.setSelectedIndex(0, animated: false)
        outer.setSelectedIndex(0, animated: false)
        XCTAssertEqual(delayed.selectedIndex, 0)
    }

    func testSharedHeaderAndIndependentListPositions() throws {
        for rtl in [false, true] {
            let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            let outer = PageViewController()
            let inner = PageViewController()
            let long = UIViewController()
            let empty = UIViewController()
            let scroll = UIScrollView()
            scroll.contentInsetAdjustmentBehavior = .never
            scroll.contentSize = CGSize(width: 1, height: 2400)
            long.view = scroll
            empty.view = UIScrollView()
            let leaves = NestedPages([long, empty])
            let pages = NestedPages([inner, UIViewController()])
            inner.dataSource = leaves
            // 在 RTL 分支提前加载内层，覆盖先持有页面、后加入外层的接入顺序。
            if rtl {
                inner.reloadData()
                XCTAssertTrue(inner.currentScrollView === scroll)
            }
            outer.dataSource = pages
            window.rootViewController = outer
            window.showForTesting()
            defer { window.closeForTesting() }
            outer.view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
            outer.headerView = UIView()
            outer.layout = PageLayout(headerHeight: 210)
            outer.reloadData()
            inner.reloadData()
            window.layoutIfNeeded()
            XCTAssertEqual(inner.isRTL, rtl)
            let range = outer.pageLayout.effectiveLayout.collapseRange
            XCTAssertGreaterThan(range, 50)
            let first = try XCTUnwrap(inner.currentRecord?.binding)
            XCTAssertTrue(first.scrollView === scroll)
            outer.setScrollView(scroll, forPageAt: 0)
            XCTAssertNil(outer.currentRecord?.binding)
            XCTAssertNotNil(inner.pageLayout.sharedHeader)
            func scrollTo(_ position: CGFloat) {
                scroll.contentOffset.y = position - scroll.adjustedContentInset.top
            }
            func checkBars(_ file: StaticString = #filePath, _ line: UInt = #line) {
                let a = outer.tabBar.convert(outer.tabBar.bounds, to: window)
                let b = inner.tabBar.convert(inner.tabBar.bounds, to: window)
                XCTAssertEqual(a.maxY, b.minY, accuracy: 1, file: file, line: line)
            }
            inner.topBounce.beginHeader(inner.vertical.tabPan, position: 0)
            XCTAssertTrue(inner.topBounce.updateHeader(raw: -45))
            XCTAssertGreaterThan(outer.bounceContentView.transform.ty, 0)
            XCTAssertEqual(inner.bounceContentView.transform.ty, 0)
            inner.topBounce.cancel()
            XCTAssertEqual(outer.bounceContentView.transform.ty, 0)
            scrollTo(range - 30)
            XCTAssertEqual(outer.collapseOffset, range - 30, accuracy: 0.5)
            checkBars()
            inner.setSelectedIndex(1, animated: false)
            let second = try XCTUnwrap(inner.currentRecord?.binding)
            XCTAssertEqual(second.position, range - 30, accuracy: 0.5)
            XCTAssertGreaterThanOrEqual(second.maximumPosition, range)
            inner.setSelectedIndex(0, animated: false)
            scrollTo(first.position + 80)
            XCTAssertEqual(outer.collapseOffset, range, accuracy: 0.5)
            XCTAssertEqual(inner.store.position(for: 0) ?? -1, 50, accuracy: 0.5)
            inner.setSelectedIndex(1, animated: false)
            XCTAssertEqual(second.position, range, accuracy: 0.5)
            XCTAssertEqual(outer.collapseOffset, range, accuracy: 0.5)
            inner.setSelectedIndex(0, animated: false)
            XCTAssertEqual(first.position, range + 50, accuracy: 0.5)
            outer.setSelectedIndex(1, animated: false)
            scrollTo(10)
            XCTAssertEqual(outer.collapseOffset, range, accuracy: 0.5)
            outer.setSelectedIndex(0, animated: false)
            XCTAssertEqual(first.position, range + 50, accuracy: 0.5)
            scrollTo(range + 5)
            XCTAssertEqual(outer.collapseOffset, range, accuracy: 0.5)
            scrollTo(range - 20)
            XCTAssertEqual(outer.collapseOffset, range - 20, accuracy: 0.5)
            checkBars()
        }
    }
}

@MainActor
private final class NestedPages: PageViewControllerDataSource {
    var pages: [UIViewController]
    init(_ pages: [UIViewController]) {
        self.pages = pages
    }

    func numberOfPages(in pageViewController: PageViewController) -> Int {
        pages.count
    }

    func pageViewController(
        _ pageViewController: PageViewController,
        identifierForPageAt index: Int
    ) -> AnyHashable {
        index
    }

    func pageViewController(
        _ pageViewController: PageViewController,
        viewControllerAt index: Int
    ) -> UIViewController {
        pages[index]
    }
}
