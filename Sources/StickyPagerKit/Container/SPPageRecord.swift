import UIKit

@MainActor
internal final class SPPageRecord {
    let identifier: AnyHashable
    let controller: UIViewController
    let safeArea: SPPageSafeArea
    var binding: SPScrollBinding?
    var isPreparingBinding = true
    var isBinding = false
    var needsBinding = false
    var scrollViewSelection = SPScrollViewBindingSelection(.automatic)
    /// 直接作为内容页且沿用自动绑定的无 Header 分页容器，共享父级折叠状态。
    var nestedPager: SPPageViewController? {
        guard scrollViewSelection.mode == .automatic, let pager = controller as? SPPageViewController,
              pager.storedHeaderView == nil, pager.storedHeaderController == nil else {
            return nil
        }
        return pager
    }

    func owns(_ scroll: UIScrollView) -> Bool {
        guard !(controller is SPPageViewController), let root = controller.viewIfLoaded else {
            return false
        }
        return scroll === root || scroll.isDescendant(of: root)
    }

    var access: UInt = 0
    init(identifier: AnyHashable, controller: UIViewController) {
        self.identifier = identifier
        self.controller = controller
        safeArea = SPPageSafeArea(controller: controller)
    }
}
