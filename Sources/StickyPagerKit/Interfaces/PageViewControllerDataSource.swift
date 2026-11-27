import UIKit

/// 同步提供页面快照。每个页面必须具有唯一且稳定的标识。
@MainActor
public protocol PageViewControllerDataSource: AnyObject {
    /// 返回页面的顶部回弹策略；nil 继承容器默认值。有效快照重载时查询，不加载页面。
    func pageViewController(
        _ pageViewController: PageViewController,
        topBounceBehaviorForPageAt index: Int
    ) -> TopBounceBehavior?
    func numberOfPages(in pageViewController: PageViewController) -> Int
    func pageViewController(_ pageViewController: PageViewController, identifierForPageAt index: Int) -> AnyHashable
    /// 返回内容页。根视图顶部始终与标签栏顶部对齐，铺满容器宽度并延伸至底边。
    /// 标签栏位于页面上方；框架为子控制器附加安全区域叠加实际栏高，移除页面时恢复业务值。
    /// 页面高度随 Header 折叠变化；内部控件使用 safeAreaLayoutGuide 避让标签栏和系统安全区域。
    /// 主要滚动视图优先使用自动 inset，框架仅补足尚未避让的标签栏遮挡，不重复叠加。
    func pageViewController(_ pageViewController: PageViewController, viewControllerAt index: Int) -> UIViewController
    /// 在页面首次绑定前提供选择，默认自动发现。缓存重建时为新控制器重新查询。
    /// 运行时设置的绑定选择优先；显式列表必须属于传入控制器的视图树。
    func pageViewController(
        _ pageViewController: PageViewController,
        scrollViewBindingFor viewController: UIViewController,
        at index: Int
    ) -> ScrollViewBinding
    func pageViewController(_ pageViewController: PageViewController, tabBarItemAt index: Int) -> TabBarItem
}

public extension PageViewControllerDataSource {
    func pageViewController(
        _ pageViewController: PageViewController,
        topBounceBehaviorForPageAt index: Int
    ) -> TopBounceBehavior? {
        nil
    }

    func pageViewController(
        _ pageViewController: PageViewController,
        scrollViewBindingFor viewController: UIViewController,
        at index: Int
    ) -> ScrollViewBinding {
        .automatic
    }

    func pageViewController(_ pageViewController: PageViewController, tabBarItemAt index: Int) -> TabBarItem {
        TabBarItem(title: "\(index + 1)")
    }
}

/// 转场完成后通知选中项；进度不会改变 selectedIndex。
@MainActor
public protocol PageViewControllerDelegate: AnyObject {
    func pageViewController(_ pageViewController: PageViewController, didSelectPageAt index: Int)
    func pageViewController(
        _ pageViewController: PageViewController,
        didScrollFrom fromIndex: Int,
        to toIndex: Int,
        progress: CGFloat
    )
    func pageViewController(
        _ pageViewController: PageViewController,
        didChangeHeaderState state: HeaderState,
        progress: CGFloat
    )
}

public extension PageViewControllerDelegate {
    func pageViewController(_ pageViewController: PageViewController, didSelectPageAt index: Int) {}
    func pageViewController(
        _ pageViewController: PageViewController,
        didScrollFrom fromIndex: Int,
        to toIndex: Int,
        progress: CGFloat
    ) {}
    func pageViewController(
        _ pageViewController: PageViewController,
        didChangeHeaderState state: HeaderState,
        progress: CGFloat
    ) {}
}
