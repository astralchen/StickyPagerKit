import UIKit

/// 导航栏决定标题区域的尺寸，内部标签栏跟随该区域伸缩。
@MainActor
internal final class ViewTitleViewContainer: UIView {
    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.layoutFittingExpandedSize.width, height: bar.sizeThatFits(bounds.size).height)
    }

    private let bar: TabBar

    init(bar: TabBar) {
        self.bar = bar
        super.init(frame: CGRect(x: 0, y: 0, width: 1, height: 44))
        BarRegistration.fill(bar, in: self)
    }

    required init?(coder: NSCoder) {
        return nil
    }
}

/// 保存单条栏当前的挂载关系，在移动和分页交接时仅撤销自己的安装。
@MainActor
internal final class BarRegistration {
    var placementOrder: UInt = 0
    let bar: TabBar
    let originalDirection: UISemanticContentAttribute
    var location: TabPageViewController.BarLocation
    var sizing: TabBarSizing = .content(minimum: 44)
    private var titleContainer: ViewTitleViewContainer?
    private var previousTitle: UIView?
    private var mountedExternally = false
    private(set) var measuredHeight: CGFloat = 0

    init(bar: TabBar, location: TabPageViewController.BarLocation) {
        self.bar = bar
        self.location = location
        originalDirection = bar.semanticContentAttribute
    }

    func matches(_ other: TabPageViewController.BarLocation) -> Bool {
        switch (location, other) {
        case (.top, .top), (.bottom, .bottom): true
        case let (.navigationItem(a), .navigationItem(b)): a === b
        case let (.custom(a, nil), .custom(b, nil)): a === b
        default: false
        }
    }

    func height(for width: CGFloat) -> CGFloat {
        switch sizing {
        case let .content(minimum): measuredHeight = max(
                minimum,
                bar.sizeThatFits(CGSize(width: width, height: 0)).height
            )
        case let .fixed(value): measuredHeight = value
        case .hidden: measuredHeight = 0
        }
        if bar.isHidden {
            measuredHeight = 0
        }
        return measuredHeight
    }

    func updateExternal(active: Bool) {
        switch location {
        case .top, .bottom: return
        default: break
        }
        guard active != mountedExternally else {
            return
        }
        guard active else {
            unmount(); return
        }
        mountedExternally = true
        switch location {
        case let .navigationItem(item):
            previousTitle = item.titleView
            let container = ViewTitleViewContainer(bar: bar)
            titleContainer = container
            item.titleView = container
        case let .custom(host, layout):
            if let layout {
                host.addSubview(bar)
                layout(bar)
            } else {
                Self.fill(bar, in: host)
            }
        default: break
        }
    }

    func unmount() {
        if case let .navigationItem(item) = location, let titleContainer, item.titleView === titleContainer {
            item.titleView = previousTitle
        }
        previousTitle = nil
        titleContainer = nil
        mountedExternally = false
        bar.removeFromSuperview()
    }

    static func fill(_ bar: TabBar, in host: UIView) {
        host.addSubview(bar)
        bar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            bar.topAnchor.constraint(equalTo: host.topAnchor),
            bar.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])
    }
}
