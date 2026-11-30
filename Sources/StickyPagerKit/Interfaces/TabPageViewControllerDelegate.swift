import UIKit

public extension TabPageViewController {
    /// 按逻辑页索引描述方向；RTL 下仍以索引递增为前进。
    enum NavigationDirection: Sendable {
        case neutral, forward, reverse

        internal init(from: CGFloat, to: CGFloat) {
            if from == to {
                self = .neutral
            } else {
                self = to > from ? .forward : .reverse
            }
        }
    }
}

/// 横向分页生命周期。所有回调均在主线程执行，并提供默认实现。
@MainActor
public protocol TabPageViewControllerDelegate: AnyObject {
    /// 开始前往目标页，此时 selectedIndex 仍为起始页。
    func pageViewController(
        _ controller: TabPageViewController,
        willScrollToPageAt index: Int,
        direction: TabPageViewController.NavigationDirection,
        animated: Bool
    )
    /// 以页为单位的连续位置；仅横向切页，y 始终为零。
    func pageViewController(
        _ controller: TabPageViewController,
        didScrollTo position: CGPoint,
        direction: TabPageViewController.NavigationDirection,
        animated: Bool
    )
    /// 页面、标签栏和外部标题栏均已提交。
    func pageViewController(
        _ controller: TabPageViewController,
        didScrollToPageAt index: Int,
        direction: TabPageViewController.NavigationDirection,
        animated: Bool
    )
    /// 返回已提交页，同时给出未完成的目标页。
    func pageViewController(
        _ controller: TabPageViewController,
        didCancelScrollToPageAt index: Int,
        returnToPageAt previousIndex: Int
    )
    /// 每次接受完整快照后调用。空快照的控制器和索引均为 nil。
    func pageViewController(
        _ controller: TabPageViewController,
        didReloadWith currentViewController: UIViewController?,
        currentPageIndex: Int?
    )
}

public extension TabPageViewControllerDelegate {
    func pageViewController(
        _ controller: TabPageViewController,
        willScrollToPageAt index: Int,
        direction: TabPageViewController.NavigationDirection,
        animated: Bool
    ) {}
    func pageViewController(
        _ controller: TabPageViewController,
        didScrollTo position: CGPoint,
        direction: TabPageViewController.NavigationDirection,
        animated: Bool
    ) {}
    func pageViewController(
        _ controller: TabPageViewController,
        didScrollToPageAt index: Int,
        direction: TabPageViewController.NavigationDirection,
        animated: Bool
    ) {}
    func pageViewController(
        _ controller: TabPageViewController,
        didCancelScrollToPageAt index: Int,
        returnToPageAt previousIndex: Int
    ) {}
    func pageViewController(
        _ controller: TabPageViewController,
        didReloadWith currentViewController: UIViewController?,
        currentPageIndex: Int?
    ) {}
}
