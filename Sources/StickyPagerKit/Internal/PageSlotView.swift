import UIKit

/// 分页槽参与原生滚动。补足横移时由 UIKit 扣除的侧向安全区，保留业务控制器的直接父级。
@MainActor
internal final class PageSlotView: UIView {
    private weak var page: UIView?
    private weak var viewport: UIView?
    private weak var safeArea: PageSafeArea?
    private var originalPreservation: Bool?
    private var restingMargins = UIEdgeInsets.zero
    private var restingSafeArea = UIEdgeInsets.zero

    func install(_ page: UIView, viewport: UIView, safeArea: PageSafeArea) {
        self.page = page
        self.viewport = viewport
        self.safeArea = safeArea
        autoresizesSubviews = false
        insetsLayoutMarginsFromSafeArea = false
        layoutMargins = .zero
        preservesSuperviewLayoutMargins = true
        addSubview(page)
        page.frame = bounds
        recordRestingGeometry(of: page)
    }

    private func recordRestingGeometry(of page: UIView) {
        restingMargins = page.layoutMargins
        restingSafeArea = page.safeAreaInsets
    }

    private func restoreMargins(of page: UIView) {
        guard let originalPreservation else {
            return
        }
        self.originalPreservation = nil
        layoutMargins = .zero
        preservesSuperviewLayoutMargins = true
        page.preservesSuperviewLayoutMargins = originalPreservation
        page.insetsLayoutMarginsFromSafeArea = true
    }

    func layoutAppearingPage() {
        guard let page, page.window != nil else {
            return
        }
        // UIKit 在开始 appearance 后的首次布局才给新控制器根视图下发安全区和系统最小边距。
        page.setNeedsLayout()
        page.layoutIfNeeded()
        update()
        page.layoutIfNeeded()
    }

    func update() {
        guard let page, let viewport, let safeArea, viewport.window != nil else {
            return
        }
        let safe = viewport.safeAreaInsets
        let dx = convert(bounds, to: viewport).minX - viewport.bounds.minX
        // 右移逐渐脱离左侧遮挡，左移逐渐脱离右侧遮挡。补偿以整个视口的真实遮挡为上限。
        safeArea.setHorizontalContribution(left: min(safe.left, max(0, dx)), right: min(safe.right, max(0, -dx)))
        guard self.page === page else {
            return
        }
        if dx == 0 {
            restoreMargins(of: page)
            recordRestingGeometry(of: page)
            return
        }
        if originalPreservation == nil {
            guard page.insetsLayoutMarginsFromSafeArea else {
                return
            }
            originalPreservation = page.preservesSuperviewLayoutMargins
            preservesSuperviewLayoutMargins = false
            page.insetsLayoutMarginsFromSafeArea = false
            page.preservesSuperviewLayoutMargins = true
        }
        let business = safeArea.businessInsets
        let stable = UIEdgeInsets(
            top: max(0, restingMargins.top - restingSafeArea.top) + page.safeAreaInsets.top,
            left: max(0, restingMargins.left - restingSafeArea.left) + max(0, safe.left + business.left),
            bottom: max(0, restingMargins.bottom - restingSafeArea.bottom) + page.safeAreaInsets.bottom,
            right: max(0, restingMargins.right - restingSafeArea.right) + max(0, safe.right + business.right)
        )
        if layoutMargins != stable {
            layoutMargins = stable
        }
    }

    override func willRemoveSubview(_ subview: UIView) {
        super.willRemoveSubview(subview)
        guard subview === page else {
            return
        }
        page = nil
        restoreMargins(of: subview)
        safeArea?.setHorizontalContribution(left: 0, right: 0)
        removeFromSuperview()
    }
}
