import UIKit

extension UIView {
    /// 分页快照和选中项可以在挂载前同步更新，子树的布局留到窗口提供实际几何后执行。
    func layoutIfNeededInWindow() {
        if window != nil {
            layoutIfNeeded()
        } else {
            setNeedsLayout()
        }
    }
}
