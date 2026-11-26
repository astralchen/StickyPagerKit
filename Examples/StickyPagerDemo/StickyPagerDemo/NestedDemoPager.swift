import UIKit
import StickyPagerKit

/// 共用一个外层 Header 的两级标签；两层都沿用默认滚动绑定。
@MainActor
final class NestedDemoPager: SPPageViewController, SPPageViewControllerDataSource {
    private let inner: Bool
    private var titles: [String] {
        inner ? ["长列表", "短列表", "空列表"] : ["专题", "其他"]
    }

    init(inner: Bool = false) {
        self.inner = inner
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if !inner {
            if ProcessInfo.processInfo.arguments.contains("--rtl") {
                view.semanticContentAttribute = .forceRightToLeft
            }
            title = "双层分页"
            headerView = DemoHeaderView()
            layout = SPPageLayout(headerHeight: 240)
        }
        topBounceBehavior = .page
        dataSource = self
        reloadData()
    }

    func numberOfPages(in pageViewController: SPPageViewController) -> Int {
        titles.count
    }

    func pageViewController(
        _ pageViewController: SPPageViewController,
        identifierForPageAt index: Int
    ) -> AnyHashable {
        titles[index]
    }

    func pageViewController(
        _ pageViewController: SPPageViewController,
        tabBarItemAt index: Int
    ) -> SPTabBarItem {
        SPTabBarItem(title: titles[index])
    }

    func pageViewController(
        _ pageViewController: SPPageViewController,
        viewControllerAt index: Int
    ) -> UIViewController {
        if !inner, index == 0 {
            return NestedDemoPager(inner: true)
        }
        let page: DemoList
        if inner, index == 0, ProcessInfo.processInfo.arguments.contains("--measure-indicator-end") {
            page = IndicatorRegressionList(count: 100)
        } else {
            page = DemoList(count: inner ? [100, 3, 0][index] : 20)
        }
        page.tableView.accessibilityIdentifier = "nested." + titles[index]
        return page
    }
}

/// 仅供真实手势测试读取最后一行的测量值。先采样列表，再创建同窗口的系统对照。
@MainActor
private final class IndicatorRegressionList: DemoList {
    override func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            measureIndicatorAtBottom()
        }
    }

    override func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        measureIndicatorAtBottom()
    }

    private func measureIndicatorAtBottom() {
        guard let table = tableView, let window = table.window,
              abs(table.bounds.maxY - table.contentSize.height - table.adjustedContentInset.bottom) <= 1,
              let lastCell = table.cellForRow(at: IndexPath(row: count - 1, section: 0)) else {
            return
        }
        func thumbEnd(in scroll: UIScrollView) -> CGFloat? {
            let thumb = scroll.subviews.first {
                !$0.isHidden && $0.alpha > 0 && $0.bounds.width > 0
                    && $0.bounds.width < 10 && $0.bounds.height > $0.bounds.width
            }
            return thumb.map { $0.convert($0.bounds, to: window).maxY }
        }
        guard let actual = thumbEnd(in: table) else {
            return
        }
        let reference = UIScrollView(frame: table.convert(table.bounds, to: window))
        window.addSubview(reference)
        defer { reference.removeFromSuperview() }
        reference.contentSize = table.contentSize
        reference.layoutIfNeeded()
        reference.contentOffset.y = reference.contentSize.height + reference.adjustedContentInset.bottom
            - reference.bounds.height
        reference.flashScrollIndicators()
        reference.layoutIfNeeded()
        guard let native = thumbEnd(in: reference) else {
            return
        }
        let values = ["actual": actual, "native": native, "safeBottom": window.safeAreaLayoutGuide.layoutFrame.maxY]
        if let data = try? JSONEncoder().encode(values) {
            lastCell.accessibilityValue = String(decoding: data, as: UTF8.self)
        }
    }
}
