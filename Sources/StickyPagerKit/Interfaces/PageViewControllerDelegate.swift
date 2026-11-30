import UIKit

public extension PageViewController {
    /// 横向分页的逻辑方向，与 TabPageViewController 共用。
    typealias NavigationDirection = TabPageViewController.NavigationDirection
}

/// 通知横向分页、快照重载及 Header 状态变化。所有方法均在主线程执行，并提供默认实现。
@MainActor
public protocol PageViewControllerDelegate: AnyObject {
    /// 切页提交或重载改变选中页时回报逻辑索引。
    func pageViewController(_ pageViewController: PageViewController, didSelectPageAt index: Int)
    /// 回报起始页到目标页的分页进度，范围为 0 到 1。
    func pageViewController(
        _ pageViewController: PageViewController,
        didScrollFrom fromIndex: Int,
        to toIndex: Int,
        progress: CGFloat
    )
    /// 回报共享 Header 的状态与折叠进度。
    func pageViewController(
        _ pageViewController: PageViewController,
        didChangeHeaderState state: HeaderState,
        progress: CGFloat
    )

    /// 开始前往目标页，此时 selectedIndex 仍为起始页。animated 表示内容页使用程序化滚动动画。
    func pageViewController(
        _ controller: PageViewController,
        willScrollToPageAt index: Int,
        direction: PageViewController.NavigationDirection,
        animated: Bool
    )
    /// 以页为单位的连续位置；仅横向切页，y 始终为零。
    func pageViewController(
        _ controller: PageViewController,
        didScrollTo position: CGPoint,
        direction: PageViewController.NavigationDirection,
        animated: Bool
    )
    /// 目标页和标签栏均已提交，selectedViewController 已更新。
    func pageViewController(
        _ controller: PageViewController,
        didScrollToPageAt index: Int,
        direction: PageViewController.NavigationDirection,
        animated: Bool
    )
    /// 返回已提交页，同时给出未完成的目标页。
    func pageViewController(
        _ controller: PageViewController,
        didCancelScrollToPageAt index: Int,
        returnToPageAt previousIndex: Int
    )
    /// 每次接受完整快照后调用。空快照的控制器和索引均为 nil。
    func pageViewController(
        _ controller: PageViewController,
        didReloadWith currentViewController: UIViewController?,
        currentPageIndex: Int?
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

    func pageViewController(
        _ controller: PageViewController,
        willScrollToPageAt index: Int,
        direction: PageViewController.NavigationDirection,
        animated: Bool
    ) {}
    func pageViewController(
        _ controller: PageViewController,
        didScrollTo position: CGPoint,
        direction: PageViewController.NavigationDirection,
        animated: Bool
    ) {}
    func pageViewController(
        _ controller: PageViewController,
        didScrollToPageAt index: Int,
        direction: PageViewController.NavigationDirection,
        animated: Bool
    ) {}
    func pageViewController(
        _ controller: PageViewController,
        didCancelScrollToPageAt index: Int,
        returnToPageAt previousIndex: Int
    ) {}
    func pageViewController(
        _ controller: PageViewController,
        didReloadWith currentViewController: UIViewController?,
        currentPageIndex: Int?
    ) {}
}
