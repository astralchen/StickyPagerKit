import UIKit
import XCTest
@testable import StickyPagerKit

@MainActor
final class TabPageViewControllerTests: XCTestCase {
    func testDelegateBalancesCompletedCancelledAndReloadedTransitions() {
        let pager = TabPageViewController()
        let source = Pages([UIViewController(), UIViewController(), UIViewController()])
        pager.dataSource = source
        pager.delegate = source
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = pager
        window.showForTesting()
        defer { window.closeForTesting() }
        pager.reloadData()
        pager.setSelectedIndex(1, animated: true)
        pager.setSelectedIndex(2, animated: false)
        XCTAssertEqual(
            source.events,
            ["reload:0", "will:1:forward:true", "cancel:1:0", "will:2:forward:false", "did:2:forward:false"]
        )
        pager.setSelectedIndex(0, animated: false)
        XCTAssertEqual(source.events.suffix(2), ["will:0:reverse:false", "did:0:reverse:false"])
        pager.dataSource = nil
        pager.reloadData()
        XCTAssertEqual(source.events.last, "reload:nil")
    }

    func testNestedEvictionRestoresInnerSelectionAndListOffset() {
        let outer = TabPageViewController()
        let source = RebuildingPages()
        outer.maximumCachedPageCount = 1
        outer.dataSource = source
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = outer
        window.showForTesting()
        defer { window.closeForTesting() }
        outer.reloadData()
        let inner = outer.selectedViewController as! TabPageViewController
        inner.setSelectedIndex(1, animated: false)
        let list = inner.selectedViewController!.view as! UIScrollView
        list.contentOffset.y = 350 - list.adjustedContentInset.top
        outer.setSelectedIndex(1, animated: false)
        XCTAssertNil(inner.parent)
        outer.setSelectedIndex(0, animated: false)
        let restored = outer.selectedViewController as! TabPageViewController
        XCTAssertFalse(inner === restored)
        XCTAssertEqual(restored.selectedIndex, 1)
        let restoredList = restored.selectedViewController!.view as! UIScrollView
        XCTAssertEqual(restoredList.contentOffset.y + restoredList.adjustedContentInset.top, 350, accuracy: 1)
    }

    func testCommittedStickyChildUsesVisibleSafeAreaBeforeFirstInteraction() {
        let outer = TabPageViewController()
        let inner = PageViewController()
        inner.headerView = UIView()
        inner.layout = PageLayout(headerHeight: 220)
        inner.loadViewIfNeeded()
        let source = Pages([UIViewController(), inner])
        let bar = TabBar()
        outer.dataSource = source
        outer.addBar(bar, at: .top)
        outer.additionalSafeAreaInsets.top = 32
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = outer
        window.showForTesting()
        defer { window.closeForTesting() }
        outer.reloadData()
        outer.setSelectedIndex(1, animated: false)

        // 刻意不再请求布局，调用方在选中提交后即可开始操作内页。
        XCTAssertEqual(inner.view.convert(inner.view.bounds, to: outer.view), outer.view.bounds)
        XCTAssertEqual(inner.pagingView.frame.minY, bar.frame.maxY, accuracy: 0.5)
        XCTAssertEqual(inner.pagingView.frame.maxY, outer.view.bounds.maxY, accuracy: 0.5)
    }

    func testSharedTitleAndLayerInsets() {
        let outer = TabPageViewController()
        let first = TabPageViewController()
        let second = TabPageViewController()
        let list = UIViewController()
        let outerSource = Pages([first, second])
        let leaves = Pages([list, UIViewController()])
        first.dataSource = leaves
        let outerBar = TabBar(), innerBar = TabBar(), secondBar = TabBar()
        let title = UIView()
        let item = outer.navigationItem
        item.titleView = title
        outer.addBar(outerBar, at: .top)
        outer.setBarSizing(.fixed(44), for: outerBar)
        first.addBar(innerBar, at: .top)
        first.setBarSizing(.fixed(36), for: innerBar)
        second.addBar(secondBar, at: .navigationItem(item: item))
        outer.dataSource = outerSource
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = UINavigationController(rootViewController: outer)
        window.showForTesting()
        defer { window.closeForTesting() }
        outer.reloadData()
        first.reloadData()
        window.layoutIfNeeded()
        let safeTop = outer.view.safeAreaLayoutGuide.layoutFrame.minY
        func leafTop() -> CGFloat {
            list.view.convert(list.view.safeAreaLayoutGuide.layoutFrame, to: outer.view).minY
        }
        XCTAssertEqual(leafTop() - safeTop, 80, accuracy: 1)
        first.addBar(innerBar, at: .navigationItem(item: item))
        window.layoutIfNeeded()
        XCTAssertTrue(innerBar.superview === item.titleView)
        XCTAssertTrue(item.titleView is ViewTitleViewContainer)
        XCTAssertEqual(leafTop() - safeTop, 44, accuracy: 1)
        outer.setSelectedIndex(1, animated: false)
        XCTAssertTrue(secondBar.superview === item.titleView)
        outer.maximumCachedPageCount = 1
        XCTAssertTrue(secondBar.superview === item.titleView)
        second.removeBar(secondBar)
        XCTAssertTrue(item.titleView === title)
    }

    func testRejectsInvalidSnapshotAndCommitsOnlyOriginatingBar() {
        let pager = TabPageViewController()
        let source = Pages([UIViewController(), UIViewController(), UIViewController()])
        let primary = TabBar(), secondary = TabBar()
        source.alternate = secondary
        primary.delegate = source
        secondary.delegate = source
        pager.dataSource = source
        pager.addBar(primary, at: .top)
        pager.addBar(secondary, at: .bottom)
        pager.reloadData()
        secondary.requestSelection(of: secondary.items[2])
        XCTAssertEqual(source.clicked.count, 1)
        XCTAssertTrue(source.clicked.first === secondary)
        XCTAssertEqual(primary.selectedIndex, 2)
        XCTAssertEqual(pager.selectedIndex, 2)
        let original = primary.items
        source.duplicate = true
        pager.reloadData()
        XCTAssertEqual(primary.items, original)
        XCTAssertEqual(secondary.selectedIndex, 2)
        pager.removeBar(primary)
        pager.removeBar(secondary)
        pager.setSelectedIndex(0, animated: false)
        XCTAssertEqual(pager.selectedIndex, 0)
    }

    func testBottomStackingAndCustomLayoutRestoreBusinessInsets() {
        let pager = TabPageViewController()
        let page = UIViewController()
        page.additionalSafeAreaInsets.bottom = 7
        let source = Pages([page])
        let first = TabBar(), second = TabBar()
        pager.dataSource = source
        let window = TestWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = pager
        window.showForTesting()
        defer { window.closeForTesting() }
        pager.addBar(first, at: .bottom)
        pager.addBar(second, at: .bottom)
        pager.setBarSizing(.fixed(48), for: first)
        pager.setBarSizing(.fixed(36), for: second)
        pager.reloadData()
        window.layoutIfNeeded()
        XCTAssertEqual(second.frame.maxY, first.frame.minY, accuracy: 0.5)
        XCTAssertEqual(page.additionalSafeAreaInsets.bottom, 91)
        XCTAssertEqual(page.view.bounds.size, pager.view.bounds.size)
        let custom = UIView(frame: CGRect(x: 0, y: 0, width: 180, height: 38))
        pager.view.addSubview(custom)
        pager.addBar(first, at: .custom(view: custom, layout: nil))
        window.layoutIfNeeded()
        XCTAssertEqual(first.frame, custom.bounds)
        XCTAssertEqual(page.additionalSafeAreaInsets.bottom, 43)
        pager.automaticallyAdjustsChildInsets = false
        window.layoutIfNeeded()
        XCTAssertEqual(page.additionalSafeAreaInsets.bottom, 7)
        XCTAssertEqual(pager.barInsets.bottom, 36)
    }
}

@MainActor
private final class Pages: TabPageViewControllerDataSource, TabBarDelegate, TabPageViewControllerDelegate {
    let pages: [UIViewController]
    var duplicate = false
    let repeated = TabBarItem(title: "重复")
    weak var alternate: TabBar?
    var clicked: [TabBar] = []

    var events: [String] = []
    func pageViewController(
        _ controller: TabPageViewController,
        willScrollToPageAt index: Int,
        direction: TabPageViewController.NavigationDirection,
        animated: Bool
    ) {
        events.append("will:\(index):\(direction):\(animated)")
    }

    func pageViewController(
        _ controller: TabPageViewController,
        didScrollToPageAt index: Int,
        direction: TabPageViewController.NavigationDirection,
        animated: Bool
    ) {
        events.append("did:\(index):\(direction):\(animated)")
    }

    func pageViewController(
        _ controller: TabPageViewController,
        didCancelScrollToPageAt index: Int,
        returnToPageAt previousIndex: Int
    ) {
        events.append("cancel:\(index):\(previousIndex)")
    }

    func pageViewController(
        _ controller: TabPageViewController,
        didReloadWith currentViewController: UIViewController?,
        currentPageIndex: Int?
    ) {
        events.append("reload:" + (currentPageIndex.map(String.init) ?? "nil"))
    }

    init(_ pages: [UIViewController]) {
        self.pages = pages
    }

    func numberOfPages(in pageViewController: TabPageViewController) -> Int {
        pages.count
    }

    func pageViewController(
        _ pageViewController: TabPageViewController,
        identifierForPageAt index: Int
    ) -> AnyHashable {
        index
    }

    func pageViewController(
        _ pageViewController: TabPageViewController,
        viewControllerAt index: Int
    ) -> UIViewController {
        pages[index]
    }

    func pageViewController(
        _ pageViewController: TabPageViewController,
        itemFor bar: TabBar,
        at index: Int
    ) -> TabBarItem? {
        guard bar === alternate else {
            return nil
        }
        return duplicate ? repeated : TabBarItem(title: "副栏" + String(index))
    }

    func tabBar(_ tabBar: TabBar, didSelect item: TabBarItem) {
        clicked.append(tabBar)
    }
}

@MainActor
private final class RebuildingPages: TabPageViewControllerDataSource {
    func numberOfPages(in controller: TabPageViewController) -> Int {
        2
    }

    func pageViewController(_ controller: TabPageViewController, identifierForPageAt index: Int) -> AnyHashable {
        index
    }

    func pageViewController(_ controller: TabPageViewController, viewControllerAt index: Int) -> UIViewController {
        if controller.parent == nil && controller.view.window != nil && index == 0 {
            let inner = TabPageViewController()
            inner.dataSource = self
            inner.reloadData()
            return inner
        }
        let page = UIViewController()
        let list = UIScrollView()
        list.contentSize = CGSize(width: 1, height: 3000)
        page.view = list
        return page
    }
}
