import UIKit
import XCTest
@testable import StickyPagerKit

@MainActor
final class SPNestedPagerTests: XCTestCase {
    func testRecreatedPagerRestoresSelectedLeafAndReadingPosition() throws {
        let window = SPTestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let outer = SPPageViewController()
        let pages = NestedPages([SPPageViewController(), UIViewController()])
        let lists = NestedPages([UIViewController(), UIViewController()])
        let long = UIScrollView()
        long.contentSize = CGSize(width: 1, height: 2200)
        lists.pages[1].view = long
        let original = try XCTUnwrap(pages.pages[0] as? SPPageViewController)
        original.dataSource = lists
        outer.dataSource = pages
        outer.maximumCachedPageCount = 1
        window.rootViewController = outer
        window.showForTesting()
        defer { window.closeForTesting() }
        outer.headerView = UIView()
        outer.layout = SPPageLayout(headerHeight: 200)
        outer.reloadData()
        original.reloadData()
        original.setSelectedIndex(1, animated: false)
        let range = outer.pageLayout.effectiveLayout.collapseRange
        long.contentOffset.y = range + 90 - long.adjustedContentInset.top
        outer.setSelectedIndex(1, animated: false)
        XCTAssertNil(original.parent)

        // 新控制器先作为空容器挂载，待业务首次提供非空快照后按标识恢复。
        let replacement = SPPageViewController()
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
    }

    func testSharedHeaderAndIndependentListPositions() throws {
        for rtl in [false, true] {
            let window = SPTestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            let outer = SPPageViewController()
            let inner = SPPageViewController()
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
            outer.dataSource = pages
            window.rootViewController = outer
            window.showForTesting()
            defer { window.closeForTesting() }
            outer.view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
            outer.headerView = UIView()
            outer.layout = SPPageLayout(headerHeight: 210)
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
private final class NestedPages: SPPageViewControllerDataSource {
    var pages: [UIViewController]
    init(_ pages: [UIViewController]) {
        self.pages = pages
    }

    func numberOfPages(in pageViewController: SPPageViewController) -> Int {
        pages.count
    }

    func pageViewController(
        _ pageViewController: SPPageViewController,
        identifierForPageAt index: Int
    ) -> AnyHashable {
        index
    }

    func pageViewController(
        _ pageViewController: SPPageViewController,
        viewControllerAt index: Int
    ) -> UIViewController {
        pages[index]
    }
}
