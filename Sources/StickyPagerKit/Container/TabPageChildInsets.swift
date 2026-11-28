import UIKit

/// 为全尺寸内容页分别叠加上下栏的安全区域，解绑时恢复业务最近写入的值。
@MainActor
internal final class TabPageChildInsets {
    private weak var page: UIViewController?
    private var observation: NSKeyValueObservation?
    private var base: UIEdgeInsets
    private var bars = UIEdgeInsets.zero
    private var writing: UIEdgeInsets?

    init(page: UIViewController) {
        self.page = page
        base = page.additionalSafeAreaInsets
        observation = page.observe(\.additionalSafeAreaInsets, options: [.old, .new]) { [weak self] _, change in
            MainActor.assumeIsolated {
                guard let self, let value = change.newValue, value != self.writing else {
                    return
                }
                if change.oldValue?.top != value.top {
                    self.base.top = value.top
                }
                if change.oldValue?.bottom != value.bottom {
                    self.base.bottom = value.bottom
                }
                self.base.left = value.left
                self.base.right = value.right
                self.apply()
            }
        }
    }

    func update(_ bars: UIEdgeInsets) {
        self.bars = bars
        apply()
    }

    private func apply() {
        guard let page, writing == nil else {
            return
        }
        while self.page != nil {
            var value = base
            value.top += bars.top
            value.bottom += bars.bottom
            guard page.additionalSafeAreaInsets != value else {
                return
            }
            writing = value
            page.additionalSafeAreaInsets = value
            writing = nil
        }
    }

    func detach() {
        observation?.invalidate()
        observation = nil
        if let page, page.additionalSafeAreaInsets != base {
            page.additionalSafeAreaInsets = base
        }
        page = nil
    }
}
