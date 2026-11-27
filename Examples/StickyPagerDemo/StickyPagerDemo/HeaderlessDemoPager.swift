import UIKit
import StickyPagerKit

/// 在导航栏下比较固定控件与全尺寸列表的安全区域避让。
@MainActor
final class HeaderlessDemoPager: SPPageViewController, SPPageViewControllerDataSource {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "无 Header 分页"
        extendedLayoutIncludesOpaqueBars = true
        dataSource = self
        reloadData()
    }

    func numberOfPages(in pageViewController: SPPageViewController) -> Int {
        2
    }

    func pageViewController(_ pageViewController: SPPageViewController, identifierForPageAt index: Int) -> AnyHashable {
        index
    }

    func pageViewController(_ pageViewController: SPPageViewController, tabBarItemAt index: Int) -> SPTabBarItem {
        SPTabBarItem(title: index == 0 ? "固定说明" : "列表")
    }

    func pageViewController(
        _ pageViewController: SPPageViewController,
        viewControllerAt index: Int
    ) -> UIViewController {
        index == 0 ? DemoMixedPage() : DemoList(count: 80)
    }
}
