import UIKit
import StickyPagerKit

/// 对共用回弹子页的真实触摸和还原过程采样，限 Demo UI 测试启用。
@MainActor
final class TabPageBounceProbe: NSObject, UIScrollViewDelegate {
    private weak var page: BounceDemoPage?
    private let scroll: UIScrollView
    private let titleLabel: UILabel
    private var anchors: [(view: UIView, key: String, origin: CGPoint)] = []
    private var maximumDisplacements: [String: Double] = [:]
    private var inactiveLists: [(scroll: UIScrollView, key: String, position: CGFloat)] = []
    private var peakOverscroll: CGFloat = 0
    private var dragCount = 0
    private var startY: CGFloat = 0
    private var travel: CGFloat = 0
    private var trackingPull = false

    init(page: BounceDemoPage, scroll: UIScrollView, label: UILabel) {
        self.page = page
        self.scroll = scroll
        titleLabel = label
        super.init()
        scroll.delegate = self
    }

    /// 在触摸开始时记录实际挂在窗口上的栏，以及缓存内页的阅读位置。
    private func captureReferences() {
        anchors.removeAll()
        inactiveLists.removeAll()
        maximumDisplacements.removeAll()
        guard let page, let inner = page.parent as? TabPageViewController, let window = page.view.window else {
            return
        }
        func anchor(_ view: UIView, _ key: String) {
            guard view.window === window else {
                return
            }
            anchors.append((view, key, view.convert(view.bounds, to: window).origin))
        }
        anchor(page.view, "page")
        anchor(inner.view, "innerPager")
        inner.bars.forEach { anchor($0, "innerBar") }
        guard let outer = inner.parent as? TabPageViewController else {
            return
        }
        anchor(outer.view, "outerPager")
        outer.bars.forEach { anchor($0, "outerBar") }
        if let systemBar = page.tabBarController?.tabBar {
            anchor(systemBar, "systemBar")
        }
        for case let topic as TabPageViewController in outer.children {
            for child in topic.children where child !== page && child.isViewLoaded {
                let list = (child as? BounceDemoPage)?.scroll ?? (child.viewIfLoaded as? UIScrollView)
                if let list {
                    let key = topic === inner ? "sibling" : "otherTopic"
                    inactiveLists.append((list, key, list.contentOffset.y + list.adjustedContentInset.top))
                }
            }
        }
    }

    func stop() {
        anchors.removeAll()
        inactiveLists.removeAll()
        trackingPull = false
    }

    func start() {
        guard let window = page?.view.window as? PagingTraceWindow else {
            return
        }
        window.didDispatchTouch = { [weak self] touch in self?.sample(touch) }
    }

    private func sample(_ touch: UITouch) {
        guard let window = page?.view.window else {
            return
        }
        if touch.phase == .began {
            trackingPull = scroll.bounds.contains(touch.location(in: scroll))
        }
        guard trackingPull else {
            return
        }
        let y = touch.location(in: window).y
        if touch.phase == .began {
            captureReferences()
            startY = y
            peakOverscroll = 0
            travel = 0
            dragCount += 1
        }
        travel = max(travel, y - startY)
        recordPosition()
        if touch.phase == .ended || touch.phase == .cancelled {
            trackingPull = false
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if !anchors.isEmpty {
            recordPosition()
        }
    }

    private func recordPosition() {
        let position = scroll.contentOffset.y + scroll.adjustedContentInset.top
        peakOverscroll = max(peakOverscroll, -position)
        guard let window = page?.view.window else {
            return
        }
        var movement: Double = 0
        for (view, key, start) in anchors {
            let origin = view.convert(view.bounds, to: window).origin
            let delta = hypot(origin.x - start.x, origin.y - start.y)
            maximumDisplacements[key] = max(maximumDisplacements[key] ?? 0, Double(delta))
            movement = max(movement, maximumDisplacements[key] ?? 0)
        }
        for (list, key, start) in inactiveLists {
            let delta = abs(list.contentOffset.y + list.adjustedContentInset.top - start)
            maximumDisplacements[key] = max(maximumDisplacements[key] ?? 0, Double(delta))
        }
        // UI 验收只读取采样，从不在测试过程中写入滚动坐标。
        var values = maximumDisplacements
        values["drags"] = Double(dragCount)
        values["travel"] = Double(travel)
        values["position"] = Double(position)
        values["peak"] = Double(peakOverscroll)
        values["movement"] = movement
        values["anchors"] = Double(anchors.count)
        for key in ["sibling", "otherTopic"] {
            let positions = inactiveLists.filter { $0.key == key }.map(\.position)
            values[key + "Count"] = Double(positions.count)
            values[key + "Start"] = positions.max().map(Double.init)
        }
        if let data = try? JSONEncoder().encode(values) {
            titleLabel.accessibilityValue = String(decoding: data, as: UTF8.self)
        }
    }
}

/// 真实横向转场的显示帧采样，只读取已经布局好的可见 Cell。
@MainActor
final class TabPageFirstRowProbe {
    private weak var pager: TabPageViewController?
    private weak var topBar: TabBar?
    private weak var result: UIBarButtonItem?
    private var link: CADisplayLink?
    private var samples = 0
    private var firstFraction: CGFloat = 1
    private var lastFraction: CGFloat = 0
    private var maximumError: CGFloat = 0

    init(pager: TabPageViewController, topBar: TabBar, result: UIBarButtonItem) {
        self.pager = pager
        self.topBar = topBar
        self.result = result
        let link = CADisplayLink(target: self, selector: #selector(sample))
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func sample() {
        guard let pager, let topBar, let window = topBar.window,
              let page = pager.children
                .first(where: { $0.viewIfLoaded?.accessibilityIdentifier == "tabpage.single.1" }),
              let table = page.viewIfLoaded as? UITableView,
              let cell = table.cellForRow(at: IndexPath(row: 0, section: 0)) else {
            return
        }
        let rect = table.convert(table.bounds, to: pager.view)
        let visibleWidth = rect.intersection(pager.view.bounds).width
        guard visibleWidth > 0, visibleWidth < rect.width else {
            return
        }
        let fraction = visibleWidth / rect.width
        firstFraction = min(firstFraction, fraction)
        lastFraction = max(lastFraction, fraction)
        samples += 1
        maximumError = max(
            maximumError,
            abs(cell.convert(cell.bounds, to: window).minY - topBar.convert(topBar.bounds, to: window).maxY)
        )
        result?.accessibilityValue = "\(samples),\(firstFraction),\(lastFraction),\(maximumError)"
    }
}
