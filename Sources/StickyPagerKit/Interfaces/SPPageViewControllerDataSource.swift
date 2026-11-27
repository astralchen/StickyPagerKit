import UIKit

/// 同步提供页面快照。每个页面必须具有唯一且稳定的标识。
@MainActor
public protocol SPPageViewControllerDataSource: AnyObject {
    /// 返回页面的顶部回弹策略；nil 继承容器默认值。有效快照重载时查询，不加载页面。
    func pageViewController(
        _ pageViewController: SPPageViewController,
        topBounceBehaviorForPageAt index: Int
    ) -> SPTopBounceBehavior?
    func numberOfPages(in pageViewController: SPPageViewController) -> Int
    func pageViewController(_ pageViewController: SPPageViewController, identifierForPageAt index: Int) -> AnyHashable
    /// 返回内容页。根视图始终与容器等大，顶部与容器顶边对齐。
    /// Header 和标签栏覆盖在页面上方。内部控件使用 safeAreaLayoutGuide 避让可见遮挡。
    /// 主要滚动视图保留业务 inset，框架仅补足自动调整后剩余的遮挡。
    func pageViewController(_ pageViewController: SPPageViewController, viewControllerAt index: Int) -> UIViewController
    /// 在页面首次绑定前提供选择，默认自动发现。缓存重建时为新控制器重新查询。
    /// 运行时设置的绑定选择优先；显式列表必须属于传入控制器的视图树。
    func pageViewController(
        _ pageViewController: SPPageViewController,
        scrollViewBindingFor viewController: UIViewController,
        at index: Int
    ) -> SPScrollViewBinding
    func pageViewController(_ pageViewController: SPPageViewController, tabBarItemAt index: Int) -> SPTabBarItem
}

public extension SPPageViewControllerDataSource {
    func pageViewController(
        _ pageViewController: SPPageViewController,
        topBounceBehaviorForPageAt index: Int
    ) -> SPTopBounceBehavior? {
        nil
    }

    func pageViewController(
        _ pageViewController: SPPageViewController,
        scrollViewBindingFor viewController: UIViewController,
        at index: Int
    ) -> SPScrollViewBinding {
        .automatic
    }

    func pageViewController(_ pageViewController: SPPageViewController, tabBarItemAt index: Int) -> SPTabBarItem {
        SPTabBarItem(title: "\(index + 1)")
    }
}

/// 转场完成后通知选中项；进度不会改变 selectedIndex。
@MainActor
public protocol SPPageViewControllerDelegate: AnyObject {
    func pageViewController(_ pageViewController: SPPageViewController, didSelectPageAt index: Int)
    func pageViewController(
        _ pageViewController: SPPageViewController,
        didScrollFrom fromIndex: Int,
        to toIndex: Int,
        progress: CGFloat
    )
    func pageViewController(
        _ pageViewController: SPPageViewController,
        didChangeHeaderState state: SPHeaderState,
        progress: CGFloat
    )
}

public extension SPPageViewControllerDelegate {
    func pageViewController(_ pageViewController: SPPageViewController, didSelectPageAt index: Int) {}
    func pageViewController(
        _ pageViewController: SPPageViewController,
        didScrollFrom fromIndex: Int,
        to toIndex: Int,
        progress: CGFloat
    ) {}
    func pageViewController(
        _ pageViewController: SPPageViewController,
        didChangeHeaderState state: SPHeaderState,
        progress: CGFloat
    ) {}
}
