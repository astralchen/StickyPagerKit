import UIKit

/// 管理布局事务、尺寸代次和安全区域协调，不保存页面选择或纵向历史。
@MainActor
internal final class PageLayoutCoordinator {
    private weak var host: PageViewController?
    init(host: PageViewController) {
        self.host = host
    }

    /// 外层通过移动内层根视图承担未折叠距离，内层列表只叠加已折叠的 inset。
    struct SharedHeader: Equatable {
        let recordID: ObjectIdentifier
        let range: CGFloat
        let offset: CGFloat
    }

    var sharedHeader: SharedHeader? {
        didSet {
            if (sharedHeader == nil) != (oldValue == nil), let host {
                host.vertical.stopAnimation()
                host.selection.updateScrollIndicatorVisibility()
                (host.parent as? PageViewController)?.topBounce.applyPresentation()
            }
            if sharedHeader != oldValue {
                host?.viewIfLoaded?.setNeedsLayout()
            }
        }
    }

    var scrollRange: CGFloat {
        sharedHeader?.range ?? effectiveLayout.collapseRange
    }

    private var previousScrollRange: CGFloat?
    private var previousSize: CGSize = .zero
    private var previousTabBarHeight: CGFloat = 0
    private(set) var previousBoundsSize: CGSize = .zero
    private var sizeTransitionGeneration: UInt = 0
    private(set) var isTransitioningSize = false
    private(set) var previousCollapseRange: CGFloat?
    private(set) var isLayingOutPages = false
    var effectiveLayout: PageLayout {
        guard let host else {
            return PageLayout()
        }
        let configuration = host.layout.normalized
        // 只测量 content 策略，不缓存跨业务回调可能失效的高度或安全区域。
        let measuredHeight: CGFloat?
        if case .content = configuration.tabBarSizing {
            measuredHeight = host.storedTabBar.sizeThatFits(host.view.bounds.size).height
        } else {
            measuredHeight = nil
        }
        return PageGeometry.effectiveLayout(
            configuration,
            measuredTabHeight: measuredHeight,
            hasHeader: host.hasHeader,
            safeTop: host.isViewLoaded ? host.view.safeAreaInsets.top : 0
        )
    }

    func willTransition(
        to size: CGSize,
        with coordinator: any UIViewControllerTransitionCoordinator
    ) {
        guard let host else {
            return
        }
        sizeTransitionGeneration &+= 1
        let generation = sizeTransitionGeneration
        isTransitioningSize = true
        host.forwardSizeTransition(to: size, with: coordinator)
        let queued = coordinator.animate(alongsideTransition: nil) { [weak self, weak host] _ in
            guard let self, let host, self.sizeTransitionGeneration == generation else {
                return
            }
            host.view.setNeedsLayout()
            guard host.view.window != nil else {
                self.isTransitioningSize = false
                return
            }
            host.view.layoutIfNeeded()
            for record in host.records.values {
                host.vertical.align(record)
                // 恢复 offset 可能触发自适应列表再次布局；在转场保护结束前消化回写。
                record.controller.view.setNeedsLayout()
                record.controller.view.layoutIfNeededInWindow()
                if let binding = record.binding {
                    // 延迟行高结算也可能缩短范围；保存新底部，避免下次缩放恢复过期位置。
                    host.store.clampPosition(
                        for: record.identifier,
                        maximum: max(0, binding.maximumPosition - self.scrollRange)
                    )
                }
                host.vertical.align(record)
            }
            // 事务结束后立即交还原生定位；不依据空闲期行高／offset 的相关性回滚业务写入。
            self.isTransitioningSize = false
        }
        if !queued {
            isTransitioningSize = false
        }
    }

    func layoutSubviews() {
        guard let host, host.view.window != nil else {
            return
        }
        // UIKit 的内容方向不自动传递到整棵子树；呈现层保持原容器的方向。
        let direction: UISemanticContentAttribute = host.isRTL ? .forceRightToLeft : .forceLeftToRight
        if host.bounceContentView.semanticContentAttribute != direction {
            host.bounceContentView.semanticContentAttribute = direction
            host.storedTabBar.setNeedsLayout()
        }
        let l = effectiveLayout
        let wasLayingOut = isLayingOutPages
        isLayingOutPages = true
        previousBoundsSize = host.view.bounds.size
        // 子页布局可能重入容器；内层返回时不能撤销外层仍在使用的保护。
        defer { isLayingOutPages = wasLayingOut }
        let rangeChanged = previousCollapseRange != l.collapseRange
        if rangeChanged {
            // 旋转、导航栏显隐或安全区域变化时，已吸顶的页面继续吸顶。
            let wasCollapsed = previousCollapseRange.map { $0 > 0 && host.vertical.collapseOffset >= $0 } ?? false
            host.vertical.updateCollapseRange(l.collapseRange, preservingCollapsed: wasCollapsed)
            previousCollapseRange = l.collapseRange
            host.vertical.stopAnimation()
        }
        // 页面铺满容器宽度并延伸至底边；安全区域由子页面的布局或自动滚动 inset 处理。
        let pageFrame = PageGeometry.viewport(size: host.view.bounds.size, layout: l)
        let scrollRange = sharedHeader?.range ?? l.collapseRange
        let scrollRangeChanged = previousScrollRange != scrollRange
        previousScrollRange = scrollRange
        var fullSize = pageFrame.size
        if sharedHeader != nil, let outer = host.parent as? PageViewController {
            // 父 Header 的逐帧移动会改变当前高度，但不应取消内层正在进行的手势或惯性。
            fullSize.height = outer.pagingView.bounds.height - l.minimumHeaderHeight
        }
        let sizeChanged = fullSize != previousSize || l.tabBarHeight != previousTabBarHeight
        if sizeChanged {
            host.selection.cancelPaging()
            host.vertical.stopAnimation()
            previousSize = fullSize
            previousTabBarHeight = l.tabBarHeight
        }
        let wasSuppressing = host.selection.suppressPaging
        host.selection.suppressPaging = true
        host.pagingView.frame = pageFrame
        host.pagingView.contentSize = CGSize(
            width: pageFrame.width * CGFloat(host.identifiers.count),
            height: pageFrame.height
        )
        // 转场结束 appearance 时会先清除候选页，直到选中提交前仍须保留已经抵达的视口位置。
        // 空闲时先对齐，再按新偏移布局子页及其安全区域。
        if !host.pagingView.isDragging && !host.pagingView.isDecelerating && !host.selection.isPaging {
            host.selection.alignPaging()
        }
        host.pagingView.updatePagesViewport()
        let tabBarInset = host.automaticallyAdjustsChildInsets ? l.tabBarHeight : 0
        for (id, record) in host.records {
            guard let index = host.store.snapshot.index(of: id) else {
                continue
            }
            // UIKit 也会在回顶动画中请求常规布局。离屏页等到再次进入视口才跟随 Header，
            // 尺寸、安全区折叠范围及页面物理顺序变化仍在本次布局处理。
            let root = record.controller.view!
            let frame = (root.superview as? PageSlotView)?.frame ?? root.frame
            guard sizeChanged || scrollRangeChanged || rangeChanged || record.safeArea.topContribution != tabBarInset ||
                index == host.selectedIndex ||
                frame.intersects(host.pagingView.bounds) || frame.minX != physicalIndex(index) * pageFrame.width else {
                // 业务请求的内部布局仍在当前防重入范围内结算，保留页面已有的 frame 和 inset。
                record.controller.view.layoutIfNeededInWindow()
                continue
            }
            layoutPage(record, at: index, layout: l)
            if rangeChanged || scrollRangeChanged || sizeChanged {
                host.vertical.align(record)
                // inset 与定位会触发 UITableView 的行高结算；完成布局后再恢复契约中的内容位移。
                record.binding?.scrollView.setNeedsLayout()
                record.binding?.scrollView.layoutIfNeededInWindow()
                if sizeChanged, let binding = record.binding {
                    // 放大视口可能缩短可滚动范围；同步保存位置，避免切页后恢复到旧底部以外。
                    host.store.clampPosition(for: id, maximum: max(0, binding.maximumPosition - scrollRange))
                }
                host.vertical.align(record)
            }
        }
        host.selection.suppressPaging = wasSuppressing
        if rangeChanged {
            host.vertical.publishHeader()
        } else {
            layoutHeader(currentPageOnly: true)
        }
    }

    func updateLayoutConfiguration() {
        guard let host else {
            return
        }
        guard host.isViewLoaded else {
            return
        }
        host.selection.cancelPaging()
        host.vertical.stopAnimation()
        let range = effectiveLayout.collapseRange
        let wasCollapsed = previousCollapseRange.map { $0 > 0 && host.vertical.collapseOffset >= $0 } ?? false
        // 内容自适应导致 Header 增高时，沿用安全区域变化的吸顶契约，保留正文位置。
        host.vertical.updateCollapseRange(range, preservingCollapsed: wasCollapsed)
        previousCollapseRange = range
        for record in host.records.values {
            record.binding?.setRange(sharedHeader?.range ?? range)
            host.vertical.align(record)
        }
        host.view.setNeedsLayout()
        host.view.layoutIfNeededInWindow()
        host.vertical.publishHeader()
    }

    func layoutHeader(currentPageOnly: Bool) {
        guard let host else {
            return
        }
        let l = effectiveLayout
        host.headerHost.frame = CGRect(
            x: 0,
            y: 0,
            width: host.view.bounds.width,
            height: max(0, l.headerHeight - host.vertical.collapseOffset)
        )
        host.headerHost.contentSize = CGSize(width: host.view.bounds.width, height: l.headerHeight)
        host.headerHost.contentOffset = CGPoint(x: 0, y: host.vertical.collapseOffset)
        let contentFrame = CGRect(x: 0, y: 0, width: host.view.bounds.width, height: l.headerHeight)
        host.storedHeaderView?.frame = contentFrame
        host.storedHeaderController?.view.frame = contentFrame
        // 背景铺满容器，标签栏内部负责交互内容的左右安全区域避让。
        host.storedTabBar.frame = CGRect(
            x: 0,
            y: host.headerHost.frame.maxY,
            width: host.view.bounds.width,
            height: l.tabBarHeight
        )
        let wasLayingOut = isLayingOutPages
        isLayingOutPages = true
        // 纵向滚动只移动当前页。候选页进入横向视口时再按共享 Header 布局。
        if currentPageOnly {
            if let index = host.selectedIndex, let record = host.currentRecord {
                layoutPage(record, at: index, layout: l)
            }
        } else {
            for (id, record) in host.records {
                guard let index = host.store.snapshot.index(of: id) else {
                    continue
                }
                layoutPage(record, at: index, layout: l)
            }
        }
        isLayingOutPages = wasLayingOut
        host.bounceContentView.bringSubviewToFront(host.headerHost)
        host.bounceContentView.bringSubviewToFront(host.storedTabBar)
    }

    /// 单页加载、重绑或再次显示时，仅同步该页。测量可能重入，测量后再解析当前索引。
    func layoutPage(_ record: PageRecord) {
        guard let host else {
            return
        }
        let layout = effectiveLayout
        guard host.records[record.identifier] === record,
              let index = host.store.snapshot.index(of: record.identifier) else {
            return
        }
        let wasLayingOut = isLayingOutPages
        isLayingOutPages = true
        defer { isLayingOutPages = wasLayingOut }
        layoutPage(record, at: index, layout: layout)
    }

    func layoutPage(_ record: PageRecord, at index: Int, layout: PageLayout) {
        guard let host else {
            return
        }
        let inset = max(0, layout.collapseRange - host.vertical.collapseOffset)
        let tabBarInset = host.automaticallyAdjustsChildInsets ? layout.tabBarHeight : 0
        if let child = record.controller as? PageViewController {
            child.pageLayout.sharedHeader = record.isPreparingBinding || record.nestedPager == nil ? nil :
                SharedHeader(
                    recordID: ObjectIdentifier(record),
                    range: layout.collapseRange,
                    offset: host.vertical.collapseOffset
                )
        }
        let updates = {
            let frame = PageGeometry.pageFrame(
                physicalIndex: self.physicalIndex(index),
                viewport: host.pagingView.bounds.size,
                top: inset
            )
            record.safeArea.setTopContribution(tabBarInset)
            host.pagingView.place(record.controller.view, at: frame, viewport: host.view, safeArea: record.safeArea)
            record.controller.view.layoutIfNeededInWindow()
        }
        if let binding = record.binding {
            binding.layoutPage(
                range: sharedHeader?.range ?? layout.collapseRange,
                collapse: sharedHeader?.offset ?? host.vertical.collapseOffset,
                root: record.controller.view,
                topOcclusion: tabBarInset,
                updates: updates
            )
        } else {
            updates()
        }

        // 自定义页面可能在首次布局时才创建列表。挂载后的这次布局完成后复核自动发现。
        if record.needsMountedScrollViewDiscovery, record.controller.view.window != nil {
            record.needsMountedScrollViewDiscovery = false
            if record.scrollViewSelection.mode == .automatic {
                host.vertical.bind(record)
            }
        }
    }

    func physicalIndex(_ logical: Int) -> CGFloat {
        guard let host else {
            return 0
        }
        return PageGeometry.physicalIndex(logical, count: host.identifiers.count, isRTL: host.isRTL)
    }
}
