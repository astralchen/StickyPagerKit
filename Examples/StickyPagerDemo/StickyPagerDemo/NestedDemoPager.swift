import UIKit
import StickyPagerKit

/// 共用一个外层 Header 的两级标签；两层都沿用默认滚动绑定。
@MainActor
final class NestedDemoPager: SPPageViewController, SPPageViewControllerDataSource {
    private let inner: Bool
    private var titles: [String] {
        inner ? ["长列表", "短列表", "空列表"] : ["专题", "其他"]
    }

    init(inner: Bool = false) {
        self.inner = inner
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if !inner {
            if ProcessInfo.processInfo.arguments.contains("--rtl") {
                view.semanticContentAttribute = .forceRightToLeft
            }
            title = "双层分页"
            headerView = DemoHeaderView()
            layout = SPPageLayout(headerHeight: 240)
        }
        topBounceBehavior = .page
        dataSource = self
        reloadData()
    }

    func numberOfPages(in pageViewController: SPPageViewController) -> Int {
        titles.count
    }

    func pageViewController(
        _ pageViewController: SPPageViewController,
        identifierForPageAt index: Int
    ) -> AnyHashable {
        titles[index]
    }

    func pageViewController(
        _ pageViewController: SPPageViewController,
        tabBarItemAt index: Int
    ) -> SPTabBarItem {
        SPTabBarItem(title: titles[index])
    }

    func pageViewController(
        _ pageViewController: SPPageViewController,
        viewControllerAt index: Int
    ) -> UIViewController {
        if !inner, index == 0 {
            return NestedDemoPager(inner: true)
        }
        let page = DemoList(count: inner ? [100, 3, 0][index] : 20)
        page.tableView.accessibilityIdentifier = "nested." + titles[index]
        return page
    }
}
