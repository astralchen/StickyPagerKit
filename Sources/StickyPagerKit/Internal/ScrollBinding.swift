import UIKit

/// 管理框架贡献的 inset 与显式启用的分页指示器隐藏，不占用业务 delegate。
@MainActor
internal final class ScrollBinding {
    let scrollView: UIScrollView
    var isEnteringPage: (@MainActor (ScrollBinding) -> Bool)?
    var onScroll: (@MainActor (ScrollBinding) -> Void)?
    var onScrollDisabled: (@MainActor (ScrollBinding) -> Void)?
    private var observations: [NSKeyValueObservation] = []
    private var updating = false {
        didSet { notifyLayoutAvailability() }
    }

    /// 页面准备需要写入视口和 inset，不能插入尚未完成的 UIKit setter。
    var isLayoutBusy: Bool {
        !detached && (updating || changingExternalInset)
    }

    var onLayoutAvailable: (@MainActor () -> Void)?

    private func notifyLayoutAvailability() {
        guard let resume = onLayoutAvailable, !isLayoutBusy else {
            return
        }
        onLayoutAvailable = nil
        // setter 或解绑还可能继续写入 offset。退出当前同步栈后按最新快照重新检查。
        DispatchQueue.main.async(execute: resume)
    }

    private struct Coordinates: Equatable {
        let offset: CGFloat
        let adjustedTop: CGFloat
        let contentTop: CGFloat
        let safeTop: CGFloat
        let size: CGSize
        let adjustmentBehavior: UIScrollView.ContentInsetAdjustmentBehavior

        func hasSameGeometry(as other: Self) -> Bool {
            adjustedTop == other.adjustedTop && contentTop == other.contentTop
                && safeTop == other.safeTop && size == other.size
                && adjustmentBehavior == other.adjustmentBehavior
        }
    }

    private var coordinates: Coordinates?
    private struct InsetRetraction {
        let generation: UInt
        let position: CGFloat
        let coordinates: Coordinates
    }

    private var retractionGeneration: UInt = 0
    private var pendingRetraction: InsetRetraction?
    private enum InsetKind { case content, indicator }
    private final class InsetObservation {
        var depth = 0
        var internalDepth: Int?
        var externalDepth = 0
        var externalStart: UIEdgeInsets?
    }

    private let contentInsetObservation = InsetObservation()
    private let indicatorInsetObservation = InsetObservation()
    private var changingExternalInset: Bool {
        contentInsetObservation.externalDepth > 0 || indicatorInsetObservation.externalDepth > 0
    }

    private var pendingGeometryUpdate = false
    private var pendingIndicatorUpdate = false
    private var flushingInsetUpdates = false
    private var detached = false
    private var topContribution: CGFloat = 0
    private var bottomContribution: CGFloat = 0
    private var baseInset: UIEdgeInsets
    private var baseIndicatorInset: UIEdgeInsets
    // 仅在临时隐藏期间保存业务意图；默认模式没有显隐恢复状态。
    private var hiddenIndicatorPreferences: (vertical: Bool, horizontal: Bool)?
    private enum IndicatorAxis { case vertical, horizontal }
    private var indicatorNotificationDepth: [IndicatorAxis: Int] = [:]
    private var internalIndicatorWriteDepth: [IndicatorAxis: Int] = [:]
    private var updatingIndicatorVisibility = false
    private var indicatorVisibilityGeneration: UInt = 0
    var indicatorsHiddenForPaging = false {
        didSet {
            guard oldValue != indicatorsHiddenForPaging, !detached else {
                return
            }
            indicatorVisibilityGeneration &+= 1
            if indicatorsHiddenForPaging, hiddenIndicatorPreferences == nil {
                hiddenIndicatorPreferences = (
                    scrollView.showsVerticalScrollIndicator,
                    scrollView.showsHorizontalScrollIndicator
                )
            }
            updateIndicators()
        }
    }

    private var range: CGFloat = 0
    private var pageDisplacement: CGFloat = 0
    private weak var pageRoot: UIView?
    private var topOcclusion: CGFloat = 0

    private var overlappingTop: CGFloat {
        guard topOcclusion > 0, let pageRoot else {
            return 0
        }
        let frame = scrollView.convert(scrollView.bounds, to: pageRoot)
        return min(scrollView.bounds.height, max(0, topOcclusion - (frame.minY - pageRoot.bounds.minY)))
    }

    var position: CGFloat {
        scrollView.contentOffset.y + scrollView.adjustedContentInset.top
    }

    var maximumPosition: CGFloat {
        max(
            range,
            scrollView.contentSize.height + scrollView.adjustedContentInset.top + scrollView.adjustedContentInset
                .bottom - scrollView.bounds.height
        )
    }

    init(scrollView: UIScrollView) {
        self.scrollView = scrollView
        baseInset = scrollView.contentInset
        baseIndicatorInset = scrollView.verticalScrollIndicatorInsets
        rememberCoordinates()
        observations = [
            scrollView.observe(\.contentOffset, options: [.old, .new]) { [weak self] _, change in
                MainActor.assumeIsolated {
                    guard let self, !self.updating, !self.changingExternalInset, !self.detached else {
                        return
                    }
                    if let pending = self.pendingRetraction {
                        if self.currentCoordinates == pending.coordinates {
                            return
                        }
                        self.pendingRetraction = nil
                    }
                    // 等原生 setter 完成后再补偿，避免同步回写被 UIKit 随后的旧 offset 覆盖。
                    if let position = self.positionBeforeInsetRetraction {
                        self.deferInsetRetraction(preserving: position)
                        return
                    }
                    self.rememberCoordinates()
                    self.updateIndicators()
                    // 布局回写仍需刷新指示器，但相同偏移或浮点尾差不能接管 Header 拖动。
                    guard let old = change.oldValue, let new = change.newValue, abs(new.y - old.y) > 0.001 else {
                        return
                    }
                    self.onScroll?(self)
                }
            },
            scrollView.observe(\.contentInset, options: [.prior, .old, .new]) { [weak self] _, change in
                MainActor.assumeIsolated { self?.insetChanged(.content, change: change) }
            },
            scrollView.observe(\.verticalScrollIndicatorInsets, options: [
                .prior,
                .old,
                .new
            ]) { [weak self] _, change in
                MainActor.assumeIsolated { self?.insetChanged(.indicator, change: change) }
            },
            scrollView.observe(\.showsVerticalScrollIndicator, options: [.prior, .new]) { [weak self] _, change in
                MainActor.assumeIsolated { self?.indicatorChanged(.vertical, change: change) }
            },
            scrollView.observe(\.showsHorizontalScrollIndicator, options: [.prior, .new]) { [weak self] _, change in
                MainActor.assumeIsolated { self?.indicatorChanged(.horizontal, change: change) }
            },
            scrollView.observe(\.isScrollEnabled, options: [.new]) { [weak self] _, change in
                MainActor.assumeIsolated {
                    guard let self, !self.detached, change.newValue == false else {
                        return
                    }
                    self.onScrollDisabled?(self)
                }
            },
            scrollView.observe(\.contentSize, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.updateGeometry() }
            },
            scrollView.observe(\.bounds, options: [.old, .new]) { [weak self] _, change in
                guard change.oldValue?.size != change.newValue?.size else {
                    return
                }
                MainActor.assumeIsolated { self?.updateGeometry() }
            },
            scrollView.observe(\.adjustedContentInset, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.updateGeometry() }
            },
            scrollView.observe(\.automaticallyAdjustsScrollIndicatorInsets, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.updateIndicators() }
            }
        ]
    }

    // 页面记录由容器在主线程释放。同步恢复业务设置，避免旧系统的隔离析构兼容路径。
    nonisolated deinit {
        guard !detached else {
            return
        }
        MainActor.assumeIsolated { detach() }
    }

    func setRange(_ newRange: CGFloat) {
        let position = positionBeforePendingRetraction
        pendingRetraction = nil
        range = max(0, newRange)
        updateGeometry(preserving: position)
    }

    /// 将页面尺寸与折叠 inset 作为一次几何更新，避免 UIKit 的中间偏移反向驱动 Header。
    func layoutPage(
        range newRange: CGFloat,
        collapse: CGFloat,
        root: UIView? = nil,
        topOcclusion: CGFloat = 0,
        updates: () -> Void
    ) {
        guard !updating, !changingExternalInset, !detached else {
            return
        }
        let oldPosition = positionBeforePendingRetraction ?? positionBeforeInsetRetraction ?? position
        pendingRetraction = nil
        updating = true
        range = max(0, newRange)
        pageDisplacement = max(0, range - collapse)
        pageRoot = root
        self.topOcclusion = max(0, topOcclusion)
        updates()
        updating = false
        updateGeometry(preserving: oldPosition)
    }

    func setPosition(_ position: CGFloat) {
        guard !detached else {
            return
        }
        pendingRetraction = nil
        defer { rememberCoordinates() }
        let y = position - scrollView.adjustedContentInset.top
        guard abs(y - scrollView.contentOffset.y) > 0.001 else {
            return
        }
        let wasUpdating = updating
        updating = true
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: y), animated: false)
        updating = wasUpdating
        updateIndicators()
    }

    func stopDeceleration() {
        guard !detached, scrollView.isDecelerating else {
            return
        }
        pendingRetraction = nil
        defer { rememberCoordinates() }
        // 仅交接正在进行的原生减速；静止或业务程序化动画不发送额外的停止定位。
        updating = true
        scrollView.setContentOffset(scrollView.contentOffset, animated: false)
        updating = false
        flushInsetUpdates()
    }

    func detach() {
        guard !detached else {
            return
        }
        let pendingPosition = positionBeforePendingRetraction
        pendingRetraction = nil
        // 外部 setter 的后置通知可能尚未送达；变化方向已经是业务基准，
        // 不能再从该值扣除旧贡献，未变化方向则沿用已保存的基准。
        if contentInsetObservation.externalDepth > 0 {
            baseInset = Self.updatedBase(
                baseInset,
                from: contentInsetObservation.externalStart,
                to: scrollView.contentInset
            )
        }
        if indicatorInsetObservation.externalDepth > 0 {
            baseIndicatorInset = Self.updatedBase(
                baseIndicatorInset,
                from: indicatorInsetObservation.externalStart,
                to: scrollView.verticalScrollIndicatorInsets
            )
        }
        if hiddenIndicatorPreferences != nil {
            for axis in [IndicatorAxis.vertical, .horizontal] {
                let depth = indicatorNotificationDepth[axis, default: 0]
                guard depth > 0, internalIndicatorWriteDepth[axis] != depth else {
                    continue
                }
                switch axis {
                case .vertical: hiddenIndicatorPreferences?.vertical = scrollView.showsVerticalScrollIndicator
                case .horizontal: hiddenIndicatorPreferences?.horizontal = scrollView.showsHorizontalScrollIndicator
                }
            }
        }
        detached = true
        notifyLayoutAvailability()
        observations.forEach { $0.invalidate() }
        observations.removeAll()
        onScroll = nil
        onScrollDisabled = nil
        let oldPosition = pendingPosition ?? position
        let contentPosition = oldPosition - ScrollGeometry.collapse(oldPosition, range: range)
        // 独立收尾对象也适用于 deinit，此时原观察者的 weak self 已不可用。
        let restoration = DetachRestoration(
            scrollView: scrollView,
            indicatorInset: baseIndicatorInset,
            preferences: hiddenIndicatorPreferences
        )
        hiddenIndicatorPreferences = nil
        indicatorVisibilityGeneration &+= 1
        restoration.restore(contentInset: baseInset)
        let desired = contentPosition - scrollView.adjustedContentInset.top
        if abs(scrollView.contentOffset.y - desired) > 0.001 {
            scrollView.contentOffset.y = desired
        }
    }

    /// 仅在解绑恢复期间捕获新设置，不再叠加贡献或触发容器协调。
    @MainActor private final class DetachRestoration {
        let scrollView: UIScrollView
        var contentInset: UIEdgeInsets = .zero
        var indicatorInset: UIEdgeInsets
        var preferences: (vertical: Bool, horizontal: Bool)?
        var observations: [NSKeyValueObservation] = []
        var depths: [IndicatorAxis: Int] = [:]
        var internalDepths: [IndicatorAxis: Int] = [:]
        var generation: UInt = 0
        private let contentObservation = InsetObservation()
        private let indicatorObservation = InsetObservation()
        private var insetWrites: [InsetKind: UIEdgeInsets] = [:]
        private var visibilityWrites: [IndicatorAxis: Bool] = [:]

        init(scrollView: UIScrollView, indicatorInset: UIEdgeInsets, preferences: (vertical: Bool, horizontal: Bool)?) {
            self.scrollView = scrollView
            self.indicatorInset = indicatorInset
            self.preferences = preferences
        }

        func restore(contentInset: UIEdgeInsets) {
            self.contentInset = contentInset
            defer {
                observations.forEach { $0.invalidate() }
                observations.removeAll()
            }
            // 恢复 setter 的前置通知也可嵌套业务赋值；跟踪两种 inset 的通知层级，
            // 忽略框架旧参数的写入，保留嵌套业务基准，必要时在 setter 返回后重新恢复。
            for kind in [InsetKind.content, .indicator] {
                let keyPath = kind == .content ? \UIScrollView.contentInset : \UIScrollView
                    .verticalScrollIndicatorInsets
                observations.append(scrollView.observe(keyPath, options: [
                    .prior,
                    .old,
                    .new
                ]) { [weak self] _, change in
                    MainActor.assumeIsolated { self?.insetChanged(kind, change: change) }
                })
            }
            if preferences != nil {
                for axis in [IndicatorAxis.vertical, .horizontal] {
                    let keyPath = axis == .vertical ? \UIScrollView.showsVerticalScrollIndicator
                        : \UIScrollView.showsHorizontalScrollIndicator
                    observations.append(scrollView.observe(keyPath, options: [
                        .prior,
                        .old,
                        .new
                    ]) { [weak self] _, change in
                        MainActor.assumeIsolated { self?.visibilityChanged(axis, change: change) }
                    })
                }
            }
            while true {
                let restorationGeneration = generation
                writeInset(self.contentInset, kind: .content)
                writeInset(indicatorInset, kind: .indicator)
                while let preferences {
                    let currentGeneration = generation
                    writeVisibility(preferences.vertical, axis: .vertical)
                    guard currentGeneration == generation else {
                        continue
                    }
                    writeVisibility(preferences.horizontal, axis: .horizontal)
                    guard currentGeneration == generation else {
                        continue
                    }
                    break
                }
                // 只有新业务赋值才继续收尾，不为强求属性逐值相等而重复写入。
                if restorationGeneration == generation {
                    break
                }
            }
        }

        private func insetChanged(_ kind: InsetKind, change: NSKeyValueObservedChange<UIEdgeInsets>) {
            let observation = kind == .content ? contentObservation : indicatorObservation
            if change.isPrior {
                observation.depth += 1
                guard observation.depth != observation.internalDepth else {
                    return
                }
                if observation.externalDepth == 0 {
                    observation.externalStart = change.oldValue
                }
                observation.externalDepth += 1
                return
            }
            defer { observation.depth -= 1 }
            guard observation.depth != observation.internalDepth else {
                // 业务 prior 观察者可能先于本观察者收到外层通知，嵌套 setter 此时
                // 也呈现为第一层。只有与框架本次写入目标一致才忽略该通知；old 会受先行嵌套赋值影响。
                if let write = insetWrites[kind],
                   change.newValue != write {
                    captureInset(kind, from: change.oldValue)
                    return
                }
                observation.internalDepth = nil
                return
            }
            observation.externalDepth -= 1
            guard observation.externalDepth == 0 else {
                return
            }
            captureInset(kind, from: observation.externalStart)
            observation.externalStart = nil
        }

        private func captureInset(_ kind: InsetKind, from oldValue: UIEdgeInsets?) {
            switch kind {
            case .content:
                contentInset = ScrollBinding.updatedBase(
                    contentInset,
                    from: oldValue,
                    to: scrollView.contentInset
                )
            case .indicator:
                indicatorInset = ScrollBinding.updatedBase(
                    indicatorInset,
                    from: oldValue,
                    to: scrollView.verticalScrollIndicatorInsets
                )
            }
            generation &+= 1
        }

        private func writeInset(_ inset: UIEdgeInsets, kind: InsetKind) {
            let current = kind == .content ? scrollView.contentInset : scrollView.verticalScrollIndicatorInsets
            guard current != inset else {
                return
            }
            let observation = kind == .content ? contentObservation : indicatorObservation
            let previous = observation.internalDepth
            insetWrites[kind] = inset
            observation.internalDepth = observation.depth + 1
            defer {
                observation.internalDepth = previous
                insetWrites[kind] = nil
            }
            switch kind {
            case .content: scrollView.contentInset = inset
            case .indicator: scrollView.verticalScrollIndicatorInsets = inset
            }
        }

        private func visibilityChanged(_ axis: IndicatorAxis, change: NSKeyValueObservedChange<Bool>) {
            if change.isPrior {
                depths[axis, default: 0] += 1
                return
            }
            let depth = depths[axis, default: 0]
            defer { depths[axis] = depth - 1 }
            if internalDepths[axis] == depth {
                if let write = visibilityWrites[axis],
                   change.newValue != write {
                    captureVisibility(axis)
                    return
                }
                internalDepths[axis] = nil
                return
            }
            captureVisibility(axis)
        }

        private func captureVisibility(_ axis: IndicatorAxis) {
            switch axis {
            case .vertical: preferences?.vertical = scrollView.showsVerticalScrollIndicator
            case .horizontal: preferences?.horizontal = scrollView.showsHorizontalScrollIndicator
            }
            generation &+= 1
        }

        private func writeVisibility(_ value: Bool, axis: IndicatorAxis) {
            let current = axis == .vertical ? scrollView.showsVerticalScrollIndicator : scrollView
                .showsHorizontalScrollIndicator
            guard current != value else {
                return
            }
            let previous = internalDepths[axis]
            visibilityWrites[axis] = value
            internalDepths[axis] = depths[axis, default: 0] + 1
            defer {
                internalDepths[axis] = previous
                visibilityWrites[axis] = nil
            }
            switch axis {
            case .vertical: scrollView.showsVerticalScrollIndicator = value
            case .horizontal: scrollView.showsHorizontalScrollIndicator = value
            }
        }
    }

    private func insetObservation(_ kind: InsetKind) -> InsetObservation {
        kind == .content ? contentInsetObservation : indicatorInsetObservation
    }

    private func insetChanged(_ kind: InsetKind, change: NSKeyValueObservedChange<UIEdgeInsets>) {
        guard !detached else {
            return
        }
        let observation = insetObservation(kind)
        if change.isPrior {
            observation.depth += 1
            guard observation.depth != observation.internalDepth else {
                return
            }
            if observation.externalDepth == 0 {
                observation.externalStart = change.oldValue
            }
            observation.externalDepth += 1
            return
        }
        defer {
            observation.depth -= 1
            notifyLayoutAvailability()
        }
        guard observation.depth != observation.internalDepth else {
            // 后续 KVO 观察者还可同步赋值；本次框架通知结束后不能继续占用该层级。
            observation.internalDepth = nil
            return
        }
        observation.externalDepth -= 1
        guard observation.externalDepth == 0 else {
            return
        }
        // 外部 setter 的嵌套赋值完成后再叠加贡献，避免中间回写污染外层通知。
        switch kind {
        case .content:
            baseInset = Self.updatedBase(baseInset, from: observation.externalStart, to: scrollView.contentInset)
            pendingGeometryUpdate = true
        case .indicator:
            baseIndicatorInset = Self.updatedBase(
                baseIndicatorInset,
                from: observation.externalStart,
                to: scrollView.verticalScrollIndicatorInsets
            )
            pendingIndicatorUpdate = true
        }
        observation.externalStart = nil
        flushInsetUpdates()
    }

    private func writeInset(_ inset: UIEdgeInsets, kind: InsetKind) {
        let observation = insetObservation(kind)
        let previous = observation.internalDepth
        // 只屏蔽框架 setter 本身；其回调中的业务写入有独立通知层级。
        observation.internalDepth = observation.depth + 1
        defer { observation.internalDepth = previous }
        switch kind {
        case .content: scrollView.contentInset = inset
        case .indicator: scrollView.verticalScrollIndicatorInsets = inset
        }
    }

    private func flushInsetUpdates() {
        guard !updating, !changingExternalInset, !detached, !flushingInsetUpdates else {
            return
        }
        flushingInsetUpdates = true
        defer { flushingInsetUpdates = false }
        while !detached, pendingGeometryUpdate || pendingIndicatorUpdate {
            if pendingGeometryUpdate {
                pendingGeometryUpdate = false
                updateGeometry()
            } else {
                pendingIndicatorUpdate = false
                updateIndicators()
            }
        }
    }

    /// 仅变化的方向提供新业务基准；未变化方向不能把 getter 中的框架贡献再次计入。
    private static func updatedBase(
        _ base: UIEdgeInsets,
        from oldValue: UIEdgeInsets?,
        to newValue: UIEdgeInsets
    ) -> UIEdgeInsets {
        UIEdgeInsets(
            top: oldValue?.top == newValue.top ? base.top : newValue.top,
            left: oldValue?.left == newValue.left ? base.left : newValue.left,
            bottom: oldValue?.bottom == newValue.bottom ? base.bottom : newValue.bottom,
            right: oldValue?.right == newValue.right ? base.right : newValue.right
        )
    }

    /// 仅补偿没有伴随原生 offset 移动的顶部 inset 收回。
    /// 负向／零位置仍由 UIKit 回收刷新占位；业务 inset、Safe Area 和视口变化沿用布局事务。
    private var positionBeforeInsetRetraction: CGFloat? {
        guard let old = coordinates,
              abs(scrollView.contentOffset.y - old.offset) < 0.001,
              abs(scrollView.contentInset.top - old.contentTop) < 0.001,
              abs(scrollView.safeAreaInsets.top - old.safeTop) < 0.001,
              scrollView.bounds.size == old.size,
              scrollView.contentInsetAdjustmentBehavior == old.adjustmentBehavior,
              scrollView.adjustedContentInset.top < old.adjustedTop - 0.001,
              old.offset + old.adjustedTop > 0.001 else {
            return nil
        }
        return old.offset + old.adjustedTop
    }

    private var positionBeforePendingRetraction: CGFloat? {
        guard let pending = pendingRetraction, currentCoordinates == pending.coordinates else {
            return nil
        }
        return pending.position
    }

    private var currentCoordinates: Coordinates {
        Coordinates(
            offset: scrollView.contentOffset.y,
            adjustedTop: scrollView.adjustedContentInset.top,
            contentTop: scrollView.contentInset.top,
            safeTop: scrollView.safeAreaInsets.top,
            size: scrollView.bounds.size,
            adjustmentBehavior: scrollView.contentInsetAdjustmentBehavior
        )
    }

    private func rememberCoordinates() {
        coordinates = currentCoordinates
    }

    /// UIKit 在刷新结束的同步栈中仍可能重写 offset；只在该栈退出且没有新意图时收回占位。
    private func deferInsetRetraction(preserving position: CGFloat) {
        retractionGeneration &+= 1
        let pending = InsetRetraction(
            generation: retractionGeneration,
            position: position,
            coordinates: currentCoordinates
        )
        pendingRetraction = pending
        // 重载的估算行高可能尚未结算。先在同一个几何事务内交付已排队的布局，
        // 避免 UITableView 在异步补偿之后再把旧 offset 当作锚点写回。
        // 仅覆盖本次同步布局，不延长滚动所有权，也不等待刷新状态或固定时间窗口。
        let wasUpdating = updating
        updating = true
        UIView.performWithoutAnimation {
            scrollView.layoutIfNeededInWindow()
            guard !detached, pendingRetraction?.generation == pending.generation else {
                return
            }
            // 布局回调中的业务 inset、视口或安全区域更新具有新的坐标基准。
            guard !pendingGeometryUpdate, currentCoordinates.hasSameGeometry(as: pending.coordinates) else {
                pendingRetraction = nil
                return
            }
            if abs(scrollView.contentOffset.y - pending.coordinates.offset) > 0.001 {
                scrollView.contentOffset.y = pending.coordinates.offset
            }
        }
        updating = wasUpdating
        guard !detached, pendingRetraction?.generation == pending.generation else {
            if !detached {
                rememberCoordinates()
                flushInsetUpdates()
            }
            return
        }
        guard currentCoordinates == pending.coordinates else {
            pendingRetraction = nil
            rememberCoordinates()
            return
        }
        rememberCoordinates()
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.detached, self.pendingRetraction?.generation == pending.generation else {
                return
            }
            self.pendingRetraction = nil
            guard self.currentCoordinates == pending.coordinates else {
                return
            }
            self.updateGeometry(preserving: pending.position)
        }
    }

    private func updateGeometry(preserving savedPosition: CGFloat? = nil) {
        guard !updating, !changingExternalInset, !detached else {
            return
        }
        if let pending = pendingRetraction {
            if savedPosition == nil, currentCoordinates == pending.coordinates {
                return
            }
            pendingRetraction = nil
        }
        if savedPosition == nil, let position = positionBeforeInsetRetraction {
            deferInsetRetraction(preserving: position)
            return
        }
        defer { rememberCoordinates() }
        updating = true
        let oldPosition = savedPosition ?? position
        let adjustment = scrollView.adjustedContentInset.top - scrollView.contentInset.top
        let bottomAdjustment = scrollView.adjustedContentInset.bottom - scrollView.contentInset.bottom
        // 尚未折叠的距离由页面根视图的下移承担，inset 只承担已经折叠的距离。
        // 自动 inset 已通过子页面 Safe Area 避让标签栏；仅补足 .never 等策略留下的遮挡。
        let uncoveredTop = max(0, overlappingTop - adjustment)
        topContribution = max(0, range - pageDisplacement) + uncoveredTop
        bottomContribution = range > 0 ? ScrollGeometry.shortContentInset(
            height: scrollView.bounds.height + pageDisplacement,
            contentHeight: scrollView.contentSize.height,
            baseTop: baseInset.top + adjustment + uncoveredTop,
            baseBottom: baseInset.bottom + bottomAdjustment
        ) : 0
        var inset = baseInset
        inset.top += topContribution
        inset.bottom += bottomContribution
        if scrollView.contentInset != inset {
            writeInset(inset, kind: .content)
        }
        // 业务可在 inset 回调里解绑；旧更新不能覆盖解绑已还原的正文坐标。
        guard !detached else {
            updating = false
            return
        }
        let desired = oldPosition - scrollView.adjustedContentInset.top
        if abs(scrollView.contentOffset.y - desired) > 0.001 {
            if isEnteringPage?(self) == true {
                // 入屏时撤销边距补偿可能启动原生纵向滚动动画，立即结束它并恢复正文位置。
                scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: desired), animated: false)
            } else {
                // 当前页可能正在拖动或减速，直接调整坐标以保留其滚动速度。
                scrollView.contentOffset.y = desired
            }
        }
        updating = false
        updateIndicators()
    }

    private func updateIndicators() {
        let wasUpdating = updating
        updating = true
        defer {
            updating = wasUpdating
            flushInsetUpdates()
        }
        updateIndicatorVisibility()
        guard !wasUpdating, !changingExternalInset, !detached else {
            return
        }
        if scrollView.showsVerticalScrollIndicator {
            // 仅在需要显示时更新轨道；隐藏期间不处理指示器几何。
            var inset = baseIndicatorInset
            // 自动指示器已避让 Safe Area，手动模式仅补上仍被标签栏遮挡的轨道。
            let automaticTop = scrollView.automaticallyAdjustsScrollIndicatorInsets ? scrollView.safeAreaInsets.top : 0
            inset.top += max(0, overlappingTop - automaticTop)
            inset.top += max(0, range - ScrollGeometry.collapse(position, range: range) - pageDisplacement)
            if scrollView.automaticallyAdjustsScrollIndicatorInsets {
                // 嵌套列表在零边距时可能把滑块画到屏幕边缘，旋转后也需重新计算。
                // 显式预留一个物理像素即可让 UIKit 计入安全区；再加整段安全区会重复避让。
                let safe = scrollView.safeAreaInsets
                let pixel = 1 / max(1, scrollView.traitCollection.displayScale)
                if inset.left == 0, safe.left > 0 {
                    inset.left = pixel
                }
                if inset.bottom == 0, safe.bottom > 0 {
                    inset.bottom = pixel
                }
                if inset.right == 0, safe.right > 0 {
                    inset.right = pixel
                }
            }
            if scrollView.verticalScrollIndicatorInsets != inset {
                writeInset(inset, kind: .indicator)
            }
        }
    }

    private func indicatorChanged(_ axis: IndicatorAxis, change: NSKeyValueObservedChange<Bool>) {
        if change.isPrior {
            indicatorNotificationDepth[axis, default: 0] += 1
            return
        }
        let depth = indicatorNotificationDepth[axis, default: 0]
        defer { indicatorNotificationDepth[axis] = depth - 1 }
        if internalIndicatorWriteDepth[axis] == depth {
            internalIndicatorWriteDepth[axis] = nil
            return
        }
        guard !detached, let value = change.newValue else {
            return
        }
        if hiddenIndicatorPreferences != nil {
            switch axis {
            case .vertical: hiddenIndicatorPreferences?.vertical = value
            case .horizontal: hiddenIndicatorPreferences?.horizontal = value
            }
            indicatorVisibilityGeneration &+= 1
        }
        if axis == .vertical || hiddenIndicatorPreferences != nil {
            updateIndicators()
        }
    }

    private func writeIndicator(_ visible: Bool, axis: IndicatorAxis) {
        let current = axis == .vertical ? scrollView.showsVerticalScrollIndicator : scrollView
            .showsHorizontalScrollIndicator
        guard current != visible else {
            return
        }
        // 只忽略本次框架 setter 的成对通知；回调中业务嵌套赋值（包括同值）有自己的层级。
        let previous = internalIndicatorWriteDepth[axis]
        internalIndicatorWriteDepth[axis] = indicatorNotificationDepth[axis, default: 0] + 1
        defer { internalIndicatorWriteDepth[axis] = previous }
        switch axis {
        case .vertical: scrollView.showsVerticalScrollIndicator = visible
        case .horizontal: scrollView.showsHorizontalScrollIndicator = visible
        }
    }

    private func updateIndicatorVisibility() {
        // 业务属性回调可能切换策略或解绑；串行收敛到最新状态，旧操作不再写入下一轴。
        guard !updatingIndicatorVisibility else {
            return
        }
        updatingIndicatorVisibility = true
        defer { updatingIndicatorVisibility = false }
        while let preferences = hiddenIndicatorPreferences {
            let generation = indicatorVisibilityGeneration
            let hidden = indicatorsHiddenForPaging && !detached
            let vertical = hidden ? false : preferences.vertical
            let horizontal = hidden ? false : preferences.horizontal
            writeIndicator(vertical, axis: .vertical)
            if generation != indicatorVisibilityGeneration {
                continue
            }
            writeIndicator(horizontal, axis: .horizontal)
            if generation != indicatorVisibilityGeneration {
                continue
            }
            // 两个方向均恢复后才清除意图，避免恢复中重新隐藏时采集到一半恢复的值。
            if !hidden {
                hiddenIndicatorPreferences = nil
            }
            break
        }
    }
}
