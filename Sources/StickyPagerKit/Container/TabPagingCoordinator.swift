import UIKit

/// 独立管理横向视口、页面快照、缓存和 appearance。纵向滚动属于业务页面。
@MainActor
internal final class TabPagingCoordinator: NSObject, UIScrollViewDelegate {
    private weak var host: TabPageViewController?
    let scroll = PagingScrollView()
    private let viewport = UIView()
    private var snapshot = PageSnapshot.empty
    var items: [TabBarItem] {
        snapshot.items
    }

    private(set) var index: Int?
    var current: UIViewController? {
        index.flatMap { cache[snapshot.identifiers[$0]] }
    }

    private var cache: [AnyHashable: UIViewController] = [:]
    private var childInsets: [ObjectIdentifier: PageSafeArea] = [:]
    private var barInsets = UIEdgeInsets.zero
    func applyInsets(_ insets: UIEdgeInsets) {
        guard barInsets != insets else {
            return
        }
        barInsets = insets
        for binding in childInsets.values {
            binding.setBarContribution(insets)
        }
    }

    nonisolated deinit {
        performMainActorCleanup { [childInsets] in childInsets.values.forEach { $0.detach() } }
    }

    private var recent: [AnyHashable] = []
    private var rtl = false
    private var announcedTarget: Int?
    private var animatedScroll = false
    private var lastPosition: CGFloat?

    private func direction(from: CGFloat, to: CGFloat) -> TabPageViewController.NavigationDirection {
        if from == to {
            return .neutral
        }
        return to > from ? .forward : .reverse
    }

    private func announce(_ target: Int, animated: Bool) {
        guard let host, let index, target != index, announcedTarget != target else {
            return
        }
        cancelAnnouncement()
        announcedTarget = target
        animatedScroll = animated
        lastPosition = CGFloat(index)
        host.delegate?.pageViewController(
            host,
            willScrollToPageAt: target,
            direction: direction(from: CGFloat(index), to: CGFloat(target)),
            animated: animated
        )
    }

    private func cancelAnnouncement() {
        guard let host, let target = announcedTarget, let index else {
            return
        }
        announcedTarget = nil
        host.delegate?.pageViewController(host, didCancelScrollToPageAt: target, returnToPageAt: index)
    }

    private var pageAppearance: (outgoing: UIViewController, incoming: UIViewController)?
    private var movingTo: Int?
    private weak var clickOrigin: TabBar?
    private var suppressScroll = false
    private var visible = false
    private var parentAppearing: Bool?
    private weak var appearingChild: UIViewController?
    private var pending: [() -> Void] = []
    private var updating = false
    private var loadingSnapshot = false

    private struct ReadingState {
        weak var source: UIViewController?
        var position: CGFloat?
        var selected: AnyHashable?
        var children: [AnyHashable: ReadingState] = [:]
    }

    private var history: [AnyHashable: ReadingState] = [:]

    init(host: TabPageViewController) {
        self.host = host
        super.init()
        viewport.autoresizesSubviews = false
        scroll.addSubview(viewport)
        scroll.delegate = self
        scroll.isPagingEnabled = true
        scroll.isScrollEnabled = host.isPagingEnabled
        scroll.scrollsToTop = false
        scroll.bounces = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.accessibilityIdentifier = "pages"
    }

    var isPaging: Bool {
        movingTo != nil || scroll.isDragging || scroll.isDecelerating
    }

    var logicalPosition: CGFloat {
        guard scroll.bounds.width > 0 else {
            return CGFloat(index ?? 0)
        }
        let physical = scroll.contentOffset.x / scroll.bounds.width
        return rtl ? CGFloat(snapshot.identifiers.count - 1) - physical : physical
    }

    private func serialize(_ operation: @escaping () -> Void) {
        pending.append(operation)
        guard !updating else {
            return
        }
        updating = true
        while !pending.isEmpty {
            pending.removeFirst()()
        }
        updating = false
    }

    func reload() {
        guard !loadingSnapshot else {
            return
        }
        serialize { [self] in
            guard let host else {
                return
            }
            loadingSnapshot = true
            defer { loadingSnapshot = false }
            let source = host.dataSource
            let count = max(0, source?.numberOfPages(in: host) ?? 0)
            var ids: [AnyHashable] = [], defaults: [TabBarItem] = []
            for i in 0 ..< count {
                guard let source else {
                    return
                }
                ids.append(source.pageViewController(host, identifierForPageAt: i))
                defaults.append(source.pageViewController(host, tabBarItemAt: i))
            }
            guard let next = PageSnapshot(identifiers: ids, items: defaults) else {
                return
            }
            var barItems: [(TabBar, [TabBarItem])] = []
            for bar in host.bars {
                guard let items = host.resolveItems(for: bar, defaults: defaults) else {
                    return
                }
                barItems.append((bar, items))
            }
            cancel()
            let old = current
            let oldID = index.map { snapshot.identifiers[$0] }
            snapshot = next
            index = ScrollGeometry.selectedIndex(oldID: oldID, oldIndex: index, identifiers: ids)
            (old as? TabPageViewController)?.refreshExternalBars()
            let page = index.flatMap(load)
            changeAppearance(from: old, to: page, animated: false)
            for id in Array(cache.keys) where next.index(of: id) == nil {
                remove(id)
            }
            history = history.filter { next.index(of: $0.key) != nil }
            for (bar, items) in barItems where host.bars.contains(where: { $0 === bar }) {
                bar.setItems(items)
            }
            synchronize(animated: false)
            updateGeometry()
            showPages()
            host.refreshExternalBars()
            trim()
            host.delegate?.pageViewController(host, didReloadWith: current, currentPageIndex: index)
        }
    }

    @discardableResult private func load(_ i: Int) -> UIViewController? {
        guard let host, snapshot.identifiers.indices.contains(i) else {
            return nil
        }
        let id = snapshot.identifiers[i]
        recent.removeAll { $0 == id }
        recent.append(id)
        if let page = cache[id] {
            return page
        }
        guard let page = host.dataSource?.pageViewController(host, viewControllerAt: i), page.parent == nil,
              page !== host else {
            return nil
        }
        cache[id] = page
        host.addChild(page)
        viewport.addSubview(page.view)
        let binding = PageSafeArea(controller: page)
        childInsets[ObjectIdentifier(page)] = binding
        binding.setBarContribution(barInsets)
        scroll.place(page.view, at: viewportFrame(for: i), viewport: host.view, safeArea: binding)
        page.didMove(toParent: host)
        page.view.layoutIfNeededInWindow()
        if let state = history.removeValue(forKey: id), state.source !== page {
            restore(state, in: page)
        }
        return page
    }

    private func readingState(of page: UIViewController) -> ReadingState {
        if let inner = page as? TabPageViewController {
            let pages = inner.pages
            var children = pages.history
            for (id, page) in pages.cache {
                children[id] = pages.readingState(of: page)
            }
            return ReadingState(
                source: page,
                selected: pages.index.map { pages.snapshot.identifiers[$0] },
                children: children
            )
        }
        let list = page.viewIfLoaded.flatMap(ScrollViewDiscovery.find)
        return ReadingState(
            source: page,
            position: list.map { max(0, $0.contentOffset.y + $0.adjustedContentInset.top) }
        )
    }

    private func restore(_ state: ReadingState, in page: UIViewController) {
        if let inner = page as? TabPageViewController {
            let pages = inner.pages
            pages.history = state.children
            for (id, leaf) in pages.cache {
                if let saved = pages.history.removeValue(forKey: id), saved.source !== leaf {
                    pages.restore(
                        saved,
                        in: leaf
                    )
                }
            }
            if let id = state.selected, let i = pages.snapshot.index(of: id) {
                pages.select(i, animated: false)
            }
        } else if let position = state.position, let list = page.viewIfLoaded.flatMap(ScrollViewDiscovery.find) {
            let maxY = max(
                -list.adjustedContentInset.top,
                list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height
            )
            list.contentOffset.y = min(maxY, position - list.adjustedContentInset.top)
        }
    }

    private func remove(_ id: AnyHashable) {
        guard let page = cache.removeValue(forKey: id) else {
            return
        }
        if snapshot.index(of: id) != nil {
            history[id] = readingState(of: page)
        }
        recent.removeAll { $0 == id }
        childInsets.removeValue(forKey: ObjectIdentifier(page))?.detach()
        page.willMove(toParent: nil)
        page.viewIfLoaded?.removeFromSuperview()
        page.removeFromParent()
    }

    func trim(limit: Int? = nil) {
        let capacity = max(1, limit ?? host?.maximumCachedPageCount ?? 3)
        for id in recent where cache.count > capacity {
            guard let i = snapshot.index(of: id), i != index, i != movingTo,
                  !isPageVisible(at: i) else {
                continue
            }
            remove(id)
        }
    }

    private func frame(_ i: Int) -> CGRect {
        let x = PageGeometry.physicalIndex(i, count: snapshot.identifiers.count, isRTL: rtl) * scroll.bounds.width
        return CGRect(origin: CGPoint(x: x, y: 0), size: scroll.bounds.size)
    }

    private func viewportFrame(for index: Int) -> CGRect {
        frame(index).offsetBy(dx: -scroll.bounds.minX, dy: 0)
    }

    private func isPageVisible(at index: Int) -> Bool {
        viewportFrame(for: index).intersection(viewport.bounds).width > 0
    }

    /// 子页使用视口局部坐标。横向入屏会改变子页的 frame，使 UIKit 重新传递安全区域。
    private func layoutViewport() {
        if viewport.frame != scroll.bounds {
            viewport.frame = scroll.bounds
        }
        for (id, page) in cache {
            guard let i = snapshot.index(of: id) else {
                continue
            }
            let rect = viewportFrame(for: i)
            if let host, let binding = childInsets[ObjectIdentifier(page)] {
                scroll.place(page.view, at: rect, viewport: host.view, safeArea: binding)
            }
        }
    }

    func layout(viewport: CGRect, rtl: Bool) {
        let changed = self.rtl != rtl || scroll.bounds.width != viewport.width
        if changed {
            if scroll
                .isDragging {
                scroll.panGestureRecognizer.isEnabled = false; scroll.panGestureRecognizer.isEnabled = true
            }
            cancel()
            self.rtl = rtl
        }
        let previous = suppressScroll
        suppressScroll = true
        if scroll.frame != viewport {
            scroll.frame = viewport
        }
        updateGeometry()
        suppressScroll = previous
        showPages()
    }

    private func updateGeometry() {
        let previous = suppressScroll
        suppressScroll = true
        defer { suppressScroll = previous }
        scroll.contentSize = CGSize(
            width: scroll.bounds.width * CGFloat(snapshot.identifiers.count),
            height: scroll.bounds.height
        )
        if !isPaging {
            align()
        }
        layoutViewport()
    }

    private func align() {
        scroll.setContentOffset(CGPoint(x: index.map { frame($0).minX } ?? 0, y: 0), animated: false)
    }

    private func showPages() {
        for (id, page) in cache {
            guard let i = snapshot.index(of: id) else {
                continue
            }
            page.view.isHidden = i != index && i != movingTo && !isPageVisible(at: i)
        }
    }

    func select(_ i: Int, animated: Bool, origin: TabBar? = nil) {
        guard snapshot.identifiers.indices.contains(i) else {
            return
        }
        let id = snapshot.identifiers[i]
        serialize { [self] in
            guard let i = snapshot.index(of: id), let host else {
                return
            }
            if movingTo == i, origin != nil {
                clickOrigin?.cancelUserSelection()
            } else {
                cancel()
            }
            if let origin, host.bars.contains(where: { $0 === origin }), origin.items.indices.contains(i) {
                origin.beginUserSelection(origin.items[i])
                clickOrigin = origin
            }
            if i == index {
                clickOrigin?.completeUserSelection(); clickOrigin = nil; return
            }
            if movingTo == i {
                return
            }
            guard let next = load(i) else {
                cancel(); return
            }
            movingTo = i
            beginPageAppearance(to: next, animated: animated)
            announce(i, animated: animated && visible && abs((index ?? i) - i) == 1)
            showPages()
            if animated, visible, let index, abs(i - index) == 1, scroll.bounds.width > 0 {
                scroll.setContentOffset(CGPoint(x: frame(i).minX, y: 0), animated: true)
            } else {
                commit(i, animated: animated && visible)
            }
        }
    }

    private func synchronize(animated: Bool) {
        for bar in host?.bars ?? [] {
            let item = index.flatMap { bar.items.indices.contains($0) ? bar.items[$0] : nil }
            bar.synchronizeSelection(item, animated: animated)
        }
    }

    private func cancel() {
        let wasPaging = isPaging
        finishPageAppearance(committing: false)
        cancelAnnouncement()
        movingTo = nil
        clickOrigin?.cancelUserSelection()
        clickOrigin = nil
        suppressScroll = true
        align()
        suppressScroll = false
        if wasPaging {
            synchronize(animated: false); showPages()
        }
    }

    private func commit(_ i: Int, animated: Bool) {
        guard let host, snapshot.identifiers.indices.contains(i), let next = load(i) else {
            cancel(); return
        }
        let old = current
        let previous = index ?? i
        let changed = i != index
        if changed {
            announce(i, animated: false)
        } else {
            cancelAnnouncement()
        }
        let finalAnimation = animatedScroll
        announcedTarget = nil
        movingTo = nil
        index = i
        (old as? TabPageViewController)?.refreshExternalBars()
        suppressScroll = true
        align()
        suppressScroll = false
        layoutViewport()
        showPages()
        if let appearance = pageAppearance {
            let matches = appearance.incoming === next
            finishPageAppearance(committing: matches)
            if !matches {
                changeAppearance(from: old, to: next, animated: animated)
            }
        } else {
            changeAppearance(from: old, to: next, animated: animated)
        }
        // UIKit 根据子页的出现状态提供安全区。在提交选择前结算最终尺寸。
        next.view.setNeedsLayout()
        next.view.layoutIfNeededInWindow()
        host.refreshExternalBars()
        synchronize(animated: animated)
        clickOrigin?.completeUserSelection()
        clickOrigin = nil
        trim()
        if changed {
            host.delegate?.pageViewController(
                host,
                didScrollToPageAt: i,
                direction: direction(from: CGFloat(previous), to: CGFloat(i)),
                animated: finalAnimation
            )
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        finishPageAppearance(committing: false)
        cancelAnnouncement()
        movingTo = nil
        clickOrigin?.cancelUserSelection()
        clickOrigin = nil
        scroll.preserveAcceptedPanDisplacement()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        layoutViewport()
        guard !suppressScroll, isPaging, let host, let index else {
            return
        }
        let position = min(CGFloat(max(0, snapshot.identifiers.count - 1)), max(0, logicalPosition))
        let target = movingTo ?? (position > CGFloat(index) ? Int(ceil(position)) : Int(floor(position)))
        guard target != index else {
            synchronize(animated: false); return
        }
        serialize { [self] in
            guard self.index == index, snapshot.identifiers.indices.contains(target) else {
                return
            }
            announce(target, animated: movingTo != nil && animatedScroll)
            guard let next = load(target) else {
                return
            }
            showPages()
            beginPageAppearance(to: next, animated: true)
            if next.view.safeAreaInsets.top == 0, host.view.safeAreaInsets.top + next.additionalSafeAreaInsets.top > 0 {
                next.view.setNeedsLayout()
                next.view.layoutIfNeededInWindow()
            }
            let progress = min(1, abs(position - CGFloat(index)) / CGFloat(abs(target - index)))
            for bar in host.bars {
                bar.setTransitionProgress(from: index, to: target, progress: progress)
            }
            let direction = direction(from: lastPosition ?? CGFloat(index), to: position)
            lastPosition = position
            host.delegate?.pageViewController(
                host,
                didScrollTo: CGPoint(x: position, y: 0),
                direction: direction,
                animated: animatedScroll
            )
        }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if scroll.panGestureRecognizer.state == .cancelled {
            cancel()
        } else if !decelerate {
            settle()
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        settle()
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        // 取消旧 UIKit 动画时，结束通知可能同步抵达。只提交仍有效且已经抵达的目标。
        guard !suppressScroll, let target = movingTo, abs(logicalPosition - CGFloat(target)) < 0.001 else {
            return
        }
        serialize { [self] in
            guard movingTo == target, abs(logicalPosition - CGFloat(target)) < 0.001 else {
                return
            }
            commit(target, animated: false)
        }
    }

    private func settle() {
        let i = Int(logicalPosition.rounded())
        serialize { [self] in commit(i, animated: false) }
    }

    /// 在目标页首次露出时转发 appearance，UIKit 才能在横向移动期间布局其安全区。
    private func beginPageAppearance(to next: UIViewController, animated: Bool) {
        guard visible, let old = current, old !== next, pageAppearance?.incoming !== next else {
            return
        }
        finishPageAppearance(committing: false)
        pageAppearance = (old, next)
        old.beginAppearanceTransition(false, animated: animated)
        next.beginAppearanceTransition(true, animated: animated)
        (next.viewIfLoaded?.superview as? PageSlotView)?.layoutAppearingPage()
    }

    private func finishPageAppearance(committing: Bool) {
        guard let transition = pageAppearance else {
            return
        }
        pageAppearance = nil
        transition.outgoing.endAppearanceTransition()
        transition.incoming.endAppearanceTransition()
        if !committing {
            transition.outgoing.beginAppearanceTransition(true, animated: false)
            transition.incoming.beginAppearanceTransition(false, animated: false)
            transition.outgoing.endAppearanceTransition()
            transition.incoming.endAppearanceTransition()
        }
    }

    private func changeAppearance(from old: UIViewController?, to next: UIViewController?, animated: Bool) {
        guard old !== next else {
            return
        }
        if visible {
            old?.beginAppearanceTransition(false, animated: animated)
            next?.beginAppearanceTransition(true, animated: animated)
            old?.endAppearanceTransition()
            next?.endAppearanceTransition()
        } else if parentAppearing == true {
            if let appearingChild {
                appearingChild.endAppearanceTransition()
                appearingChild.beginAppearanceTransition(false, animated: false)
                appearingChild.endAppearanceTransition()
            }
            appearingChild = next
            next?.beginAppearanceTransition(true, animated: animated)
        }
    }

    func parentWillAppear(_ animated: Bool) {
        beginParent(true, animated: animated)
    }

    func parentDidAppear() {
        endParent(); visible = true
    }

    func parentWillDisappear(_ animated: Bool) {
        cancel(); beginParent(false, animated: animated)
    }

    func parentDidDisappear() {
        endParent(); visible = false
    }

    private func beginParent(_ appearing: Bool, animated: Bool) {
        endParent()
        visible = false
        parentAppearing = appearing
        appearingChild = current
        current?.beginAppearanceTransition(appearing, animated: animated)
    }

    private func endParent() {
        appearingChild?.endAppearanceTransition()
        appearingChild = nil
        parentAppearing = nil
    }
}
