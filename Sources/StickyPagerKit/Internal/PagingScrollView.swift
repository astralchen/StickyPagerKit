import UIKit

@MainActor
internal final class PagingScrollView: UIScrollView, UIGestureRecognizerDelegate {
    /// 嵌套子页沿用分页内容坐标，UIKit 按当前可见视口布局列表的滚动指示器。
    private var pagesView: UIView?

    private let slots = NSHashTable<PageSlotView>.weakObjects()

    func place(_ page: UIView, at frame: CGRect, viewport: UIView, safeArea: PageSafeArea) {
        guard let parent = page.superview else {
            return
        }
        let existing = parent as? PageSlotView
        let insets = viewport.safeAreaInsets
        if insets.left > 0 || insets.right > 0 {
            let slot: PageSlotView
            if let existing {
                slot = existing
            } else {
                // 新页先在视口测量自己的系统边距，再进入滚动内容坐标。
                var restingFrame = frame
                restingFrame.origin.x = parent.bounds.minX
                slot = PageSlotView(frame: restingFrame)
                parent.insertSubview(slot, belowSubview: page)
                slot.install(page, viewport: viewport, safeArea: safeArea)
                guard page.superview === slot else {
                    return
                }
                slots.add(slot)
            }
            if slot.frame != frame {
                slot.frame = frame
            }
            if page.frame != slot.bounds {
                page.frame = slot.bounds
            }
            slot.update()
        } else {
            if let existing, let host = existing.superview, let i = host.subviews.firstIndex(of: existing) {
                host.insertSubview(page, at: i)
            }
            if page.frame != frame {
                page.frame = frame
            }
        }
    }

    func hostsPage(_ page: UIView) -> Bool {
        let surface = page.superview as? PageSlotView ?? page
        guard let host = surface.superview else {
            return false
        }
        return host === self || host === pagesView
    }

    func mountPage(_ root: UIView, inViewport: Bool) {
        let page = root.superview as? PageSlotView ?? root
        guard inViewport else {
            if page.superview !== self {
                addSubview(page)
                removeEmptyPagesViewport()
            }
            return
        }
        if pagesView == nil {
            let viewport = UIView()
            viewport.autoresizesSubviews = false
            pagesView = viewport
            insertSubview(viewport, at: 0)
            updatePagesViewport()
        }
        if page.superview !== pagesView {
            pagesView?.addSubview(page)
        }
    }

    func removeEmptyPagesViewport() {
        guard let viewport = pagesView, viewport.subviews.isEmpty else {
            return
        }
        pagesView = nil
        viewport.removeFromSuperview()
    }

    func updatePagesViewport() {
        if let pagesView, pagesView.bounds != bounds {
            pagesView.bounds = bounds
            pagesView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        }
        for slot in slots.allObjects {
            slot.update()
        }
    }

    private weak var acceptedPanWindow: UIWindow?
    private var acceptedPanStart: (point: CGPoint, size: CGSize, offset: CGPoint)?

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === panGestureRecognizer else {
            return super.gestureRecognizerShouldBegin(gestureRecognizer)
        }
        acceptedPanStart = nil
        acceptedPanWindow = nil
        let velocity = panGestureRecognizer.velocity(in: self)
        guard shouldPage(at: panGestureRecognizer.location(in: self), velocity: velocity),
              super.gestureRecognizerShouldBegin(gestureRecognizer) else {
            return false
        }
        if let window {
            acceptedPanWindow = window
            acceptedPanStart = (panGestureRecognizer.location(in: window), bounds.size, contentOffset)
        }
        return true
    }

    /// UIKit 开始拖动时会清零 translation；恢复方向判定通过后已合并的移动。
    /// 使用窗口物理坐标，仅补一次，不改变速度、吸附目标或 RTL 的逻辑索引。
    func preserveAcceptedPanDisplacement() {
        defer {
            acceptedPanStart = nil
            acceptedPanWindow = nil
        }
        guard let start = acceptedPanStart, let window, window === acceptedPanWindow,
              bounds.size == start.size, contentOffset == start.offset,
              panGestureRecognizer.state == .began || panGestureRecognizer.state == .changed else {
            return
        }
        // 仅处理 UIKit 已清零的起拖坐标；其他时序沿用原生基准。
        guard abs(panGestureRecognizer.translation(in: self).x) < 0.001 else {
            return
        }
        let acceptedPoint = convert(start.point, from: window)
        let displacement = panGestureRecognizer.location(in: self).x - acceptedPoint.x
        guard abs(displacement) > 0.001 else {
            return
        }
        let range = horizontalRange(of: self)
        let x = min(range.upper, max(range.lower, contentOffset.x - displacement))
        // 调整滚动起点，不调用会重置速度的 UIPanGestureRecognizer.setTranslation。
        setContentOffset(CGPoint(x: x, y: contentOffset.y), animated: false)
    }

    /// 内部横向列表先等待容器判定；容器仅在内部无法沿拖动方向继续滚动时开始分页。
    /// 保留 UIScrollView 自身作为 pan 的 delegate，不更换业务或 UIKit 内部代理。
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        guard gestureRecognizer === panGestureRecognizer,
              let scroll = otherGestureRecognizer.view as? UIScrollView,
              otherGestureRecognizer === scroll.panGestureRecognizer,
              scroll !== self, scroll.isDescendant(of: self) else {
            return false
        }
        return horizontalRange(of: scroll).count > 0.5
    }

    internal func shouldPage(at point: CGPoint, velocity: CGPoint) -> Bool {
        guard abs(velocity.x) > abs(velocity.y), canScroll(self, velocityX: velocity.x) else {
            return false
        }
        var candidate = hitTest(point, with: nil)
        while let view = candidate, view !== self {
            if let scroll = view as? UIScrollView, scroll.isScrollEnabled, scroll.panGestureRecognizer.isEnabled {
                if canScroll(scroll, velocityX: velocity.x) {
                    return false
                }
            }
            candidate = view.superview
        }
        return true
    }

    private func horizontalRange(of scroll: UIScrollView) -> (lower: CGFloat, upper: CGFloat, count: CGFloat) {
        let lower = -scroll.adjustedContentInset.left
        let upper = max(lower, scroll.contentSize.width - scroll.bounds.width + scroll.adjustedContentInset.right)
        return (lower, upper, upper - lower)
    }

    private func canScroll(_ scroll: UIScrollView, velocityX: CGFloat) -> Bool {
        let range = horizontalRange(of: scroll)
        guard range.count > 0.5 else {
            return false
        }
        // 使用物理方向和实际边界，RTL 无需反转；弹性越界时仍允许向内容内部拖回。
        return velocityX > 0 ? scroll.contentOffset.x > range.lower + 0.5
            : scroll.contentOffset.x < range.upper - 0.5
    }
}
