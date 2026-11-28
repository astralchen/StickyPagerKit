import UIKit

/// 提供横向分页的稳定快照、页面和标签。由业务方强引用数据源。
@MainActor
public protocol TabPageViewControllerDataSource: AnyObject {
    func numberOfPages(in controller: TabPageViewController) -> Int
    func pageViewController(_ controller: TabPageViewController, identifierForPageAt index: Int) -> AnyHashable
    func pageViewController(_ controller: TabPageViewController, viewControllerAt index: Int) -> UIViewController
    func pageViewController(_ controller: TabPageViewController, tabBarItemAt index: Int) -> TabBarItem
    /// 返回 nil 时使用本页的默认标签。
    func pageViewController(_ controller: TabPageViewController, itemFor bar: TabBar, at index: Int) -> TabBarItem?
}

public extension TabPageViewControllerDataSource {
    func pageViewController(_ controller: TabPageViewController, tabBarItemAt index: Int) -> TabBarItem {
        TabBarItem(title: String(index + 1))
    }

    func pageViewController(
        _ controller: TabPageViewController,
        itemFor bar: TabBar,
        at index: Int
    ) -> TabBarItem? {
        nil
    }
}
