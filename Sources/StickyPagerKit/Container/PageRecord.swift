import UIKit

@MainActor
internal final class PageRecord {
    let identifier: AnyHashable
    let controller: UIViewController
    let safeArea: PageSafeArea
    var binding: ScrollBinding?
    var isPreparingBinding = true
    var isBinding = false
    var needsBinding = false
    var needsMountedScrollViewDiscovery = false
    var scrollViewSelection = ScrollViewBindingSelection(.automatic)
    /// 直接作为内容页且沿用自动绑定的无 Header 分页容器，共享父级折叠状态。
    var nestedPager: PageViewController? {
        guard scrollViewSelection.mode == .automatic, let pager = controller as? PageViewController,
              pager.storedHeaderView == nil, pager.storedHeaderController == nil else {
            return nil
        }
        return pager
    }

    func owns(_ scroll: UIScrollView) -> Bool {
        guard !(controller is PageViewController), let root = controller.viewIfLoaded else {
            return false
        }
        return scroll === root || scroll.isDescendant(of: root)
    }

    func detachSharedHeader() {
        // 旧容器的主线程清理可能延后，新挂载建立的共享状态属于另一条页面记录。
        guard let child = controller as? PageViewController,
              child.pageLayout.sharedHeader?.recordID == ObjectIdentifier(self) else {
            return
        }
        child.pageLayout.sharedHeader = nil
    }

    var access: UInt = 0
    init(identifier: AnyHashable, controller: UIViewController) {
        self.identifier = identifier
        self.controller = controller
        safeArea = PageSafeArea(controller: controller)
    }
}
