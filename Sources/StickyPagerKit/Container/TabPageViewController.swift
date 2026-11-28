import UIKit

/// 可在顶部、底部、导航标题或业务视图安装多条标签栏的横向分页容器。
@MainActor
open class TabPageViewController: UIViewController {
    /// 一条标签栏的安装位置。外部宿主由调用方指定。
    public enum BarLocation {
        case top
        case bottom
        case navigationItem(item: UINavigationItem)
        case custom(view: UIView, layout: ((TabBar) -> Void)?)
    }

    /// 按注册顺序返回所有栏；首次添加前为空。
    public var bars: [TabBar] {
        registrations.map(\.bar)
    }

    /// 本层顶部、底部标签栏各自占用的高度。
    public private(set) var barInsets = UIEdgeInsets.zero
    /// 安全区域内扣除本层标签栏后的布局范围。
    public let barLayoutGuide = UILayoutGuide()
    /// 是否将本层栏高加入子页安全区域；关闭后布局指南仍然有效。
    public var automaticallyAdjustsChildInsets = true {
        didSet { viewIfLoaded?.setNeedsLayout() }
    }

    private var registrations: [BarRegistration] = []
    private var placementOrder: UInt = 0
    private var guideTop: NSLayoutConstraint?
    private var guideBottom: NSLayoutConstraint?
    private var externalBarsEnabled = true

    public weak var dataSource: (any TabPageViewControllerDataSource)?
    public weak var delegate: (any TabPageViewControllerDelegate)?
    /// 已提交的逻辑索引；空数据时为 nil。
    public var selectedIndex: Int? {
        pages.index
    }

    /// 当前选中的内容控制器。外部容器可以用它接入业务列表。
    public var selectedViewController: UIViewController? {
        pages.current
    }

    public var isPagingEnabled = true {
        didSet { pages.scroll.isScrollEnabled = isPagingEnabled }
    }

    public var maximumCachedPageCount = 3 {
        didSet { pages.trim() }
    }

    internal lazy var pages = TabPagingCoordinator(host: self)

    internal var isRTL: Bool {
        if view.semanticContentAttribute == .unspecified,
           let outer = parent as? TabPageViewController {
            return outer.isRTL
        }
        return view.effectiveUserInterfaceLayoutDirection == .rightToLeft
    }

    /// 重新读取快照，重复页面标识或同栏重复标签会拒绝整次更新。
    public func reloadData() {
        loadViewIfNeeded(); pages.reload()
    }

    /// 选择有效索引。非相邻页面直接切换，越界忽略。
    public func setSelectedIndex(_ index: Int, animated: Bool) {
        pages.select(index, animated: animated)
    }

    /// 安装或移动一条栏。复用相同的栏实例时保留页面选择与阅读位置。
    public func addBar(_ bar: TabBar, at location: BarLocation) {
        let registration: BarRegistration
        if let existing = registrations.first(where: { $0.bar === bar }) {
            if existing.matches(location) {
                return
            }
            existing.unmount()
            existing.location = location
            registration = existing
        } else {
            guard let items = resolveItems(for: bar, defaults: pages.items) else {
                return
            }
            registration = BarRegistration(bar: bar, location: location)
            registrations.append(registration)
            bar.setItems(items)
            bar.setSelectedIndex(selectedIndex, animated: false)
            if let index = selectedIndex, pages.isPaging {
                let position = pages.logicalPosition
                let target = position > CGFloat(index) ? Int(ceil(position)) : Int(floor(position))
                if target != index, items.indices.contains(target) {
                    bar.setTransitionProgress(from: index, to: target, progress: min(1, abs(position - CGFloat(index))))
                }
            }
            bar.selectionRequest = { [weak self, weak bar] item in
                guard let self, let bar, let index = bar.items.firstIndex(where: { $0 === item }) else {
                    return
                }
                pages.select(index, animated: true, origin: bar)
            }
        }
        placementOrder &+= 1
        registration.placementOrder = placementOrder
        if case let .navigationItem(item) = location {
            for other in registrations where other !== registration {
                if case let .navigationItem(otherItem) = other.location, otherItem === item {
                    removeBar(other.bar)
                }
            }
        }
        if isViewLoaded {
            mount(registration)
        }
        viewIfLoaded?.setNeedsLayout()
    }

    /// 移除该栏的布局和分页联动。
    public func removeBar(_ bar: TabBar) {
        guard let index = registrations.firstIndex(where: { $0.bar === bar }) else {
            return
        }
        let registration = registrations.remove(at: index)
        bar.selectionRequest = nil
        bar.cancelUserSelection()
        registration.unmount()
        bar.semanticContentAttribute = registration.originalDirection
        viewIfLoaded?.setNeedsLayout()
    }

    /// 设置顶部或底部栏的高度策略。栏移动后保留该策略。
    public func setBarSizing(_ sizing: TabBarSizing, for bar: TabBar) {
        registrations.first(where: { $0.bar === bar })?.sizing = sizing.normalized
        viewIfLoaded?.setNeedsLayout()
    }

    internal func resolveItems(for bar: TabBar, defaults: [TabBarItem]) -> [TabBarItem]? {
        guard let source = dataSource else {
            return defaults
        }
        let items = defaults.enumerated().map { index, item in
            source.pageViewController(self, itemFor: bar, at: index) ?? item
        }
        return Set(items.map(ObjectIdentifier.init)).count == items.count ? items : nil
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        view.clipsToBounds = true
        view.addSubview(pages.scroll)
        view.addLayoutGuide(barLayoutGuide)
        let safe = view.safeAreaLayoutGuide
        let top = barLayoutGuide.topAnchor.constraint(equalTo: safe.topAnchor)
        let bottom = barLayoutGuide.bottomAnchor.constraint(equalTo: safe.bottomAnchor)
        guideTop = top
        guideBottom = bottom
        NSLayoutConstraint.activate([
            top,
            bottom,
            barLayoutGuide.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            barLayoutGuide.trailingAnchor.constraint(equalTo: safe.trailingAnchor)
        ])
        registrations.forEach(mount)
    }

    open override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let safe = view.safeAreaInsets
        var insets = UIEdgeInsets.zero
        let width = view.bounds.width
        for entry in registrations.sorted(by: { $0.placementOrder < $1.placementOrder }) {
            let bar = entry.bar
            let direction: UISemanticContentAttribute = isRTL ? .forceRightToLeft : .forceLeftToRight
            if bar.semanticContentAttribute != direction {
                bar.semanticContentAttribute = direction
            }
            let y: CGFloat
            switch entry.location {
            case .top:
                y = safe.top + insets.top
                insets.top += entry.height(for: width)
            case .bottom:
                insets.bottom += entry.height(for: width)
                y = view.bounds.maxY - safe.bottom - insets.bottom
            default: continue
            }
            bar.frame = CGRect(x: 0, y: y, width: width, height: entry.measuredHeight)
        }
        if insets != barInsets {
            barInsets = insets
            guideTop?.constant = insets.top
            guideBottom?.constant = -insets.bottom
        }
        pages.layout(viewport: view.bounds, rtl: isRTL)
        pages.applyInsets(automaticallyAdjustsChildInsets ? insets : .zero)
    }

    private var canPresentExternalBars: Bool {
        guard externalBarsEnabled, parent != nil || viewIfLoaded?.window != nil else {
            return false
        }
        var page: UIViewController = self
        while let outer = page.parent as? TabPageViewController {
            if !outer.externalBarsEnabled {
                return false
            }
            guard outer.selectedViewController === page else {
                return false
            }
            page = outer
        }
        return true
    }

    private func mount(_ entry: BarRegistration) {
        switch entry.location {
        case .top, .bottom:
            entry.bar.translatesAutoresizingMaskIntoConstraints = true
            view.addSubview(entry.bar)
        case .navigationItem, .custom:
            entry.updateExternal(active: canPresentExternalBars)
        }
    }

    internal func refreshExternalBars() {
        if isViewLoaded {
            for entry in registrations {
                entry.updateExternal(active: canPresentExternalBars)
            }
        }
        (selectedViewController as? TabPageViewController)?.refreshExternalBars()
    }

    open override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        refreshExternalBars()
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if let gesture = navigationController?.interactivePopGestureRecognizer {
            pages.scroll.panGestureRecognizer.require(toFail: gesture)
        }
        pages.parentWillAppear(animated)
        externalBarsEnabled = true
        refreshExternalBars()
    }

    open override var shouldAutomaticallyForwardAppearanceMethods: Bool {
        false
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        pages.parentDidAppear()
        refreshExternalBars()
    }

    open override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        pages.parentWillDisappear(animated)
    }

    open override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        pages.trim(limit: 1)
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // 分页转场的 appearance 可早于提交，内页的外部栏由父层提交点交接。
        pages.parentDidDisappear()
        if !(parent is TabPageViewController) {
            externalBarsEnabled = false
            refreshExternalBars()
        }
    }

    open override func willMove(toParent parent: UIViewController?) {
        if parent == nil {
            externalBarsEnabled = false
            refreshExternalBars()
        } else {
            externalBarsEnabled = true
        }
        super.willMove(toParent: parent)
    }

    nonisolated deinit {
        performMainActorCleanup { [registrations] in
            for entry in registrations {
                entry.unmount()
                entry.bar.selectionRequest = nil
                entry.bar.semanticContentAttribute = entry.originalDirection
            }
        }
    }
}
