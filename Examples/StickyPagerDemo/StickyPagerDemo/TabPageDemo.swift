import UIKit
import StickyPagerKit

/// 两个测试入口共用方向菜单与系统导航宿主。
@MainActor
final class TabPageDemo: UIViewController {
    private enum Mode: String, CaseIterable {
        case tabs = "双层标签分页"
        case stickyOuter = "外层粘性 Header"
        case stickyInner = "内层粘性 Header"
    }

    private let nested: Bool
    private let customHost = UIView()
    private var mode = Mode.tabs
    private var pager: UIViewController?
    private var models: [DemoPageSource] = []
    private var outerDirection: UISemanticContentAttribute = .unspecified
    private var innerDirection: UISemanticContentAttribute = .unspecified
    private let primary = TabBar()
    private let secondary = TabBar()
    private var firstRowProbe: TabPageFirstRowProbe?

    init(nested: Bool) {
        self.nested = nested
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = nested ? "标签分页 · 嵌套" : "标签分页 · 无嵌套"
        view.backgroundColor = .systemBackground
        customHost.translatesAutoresizingMaskIntoConstraints = false
        customHost.isHidden = true
        view.addSubview(customHost)
        NSLayoutConstraint.activate([
            customHost.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 18),
            customHost.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -18),
            customHost.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            customHost.heightAnchor.constraint(equalToConstant: 54)
        ])
        if ProcessInfo.processInfo.arguments.contains("--rtl") {
            outerDirection = .forceRightToLeft
        }
        buildPager()
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "设置", menu: options())
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if ProcessInfo.processInfo.arguments.contains("--tab-page-first-row"),
           let tabs = pager as? TabPageViewController, let item = navigationItem.rightBarButtonItem {
            firstRowProbe = TabPageFirstRowProbe(pager: tabs, topBar: primary, result: item)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        firstRowProbe?.stop()
        firstRowProbe = nil
    }

    private func buildPager() {
        if let pager {
            // 模式切换会替换整棵分页树，先解除内页挂在本导航项上的栏。
            for controller in [pager] + pager.children {
                if let tabs = controller as? TabPageViewController {
                    tabs.bars.forEach(tabs.removeBar)
                }
            }
            pager.willMove(toParent: nil)
            pager.view.removeFromSuperview()
            pager.removeFromParent()
            navigationItem.titleView = nil
        }
        models.removeAll()
        let root: UIViewController = nested && mode == .stickyOuter ? PageViewController() : TabPageViewController()
        pager = root
        addChild(root)
        root.view.frame = view.bounds
        root.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        root.view.semanticContentAttribute = outerDirection
        view.insertSubview(root.view, belowSubview: customHost)
        root.didMove(toParent: self)
        let names = nested ? ["专题 A", "专题 B"] : ["长列表", "短列表", "普通页", "回弹"]
        let source = DemoPageSource(names: names) { [weak self] index in
            guard let self else {
                return UIViewController()
            }
            return nested ? makeInner(section: index) : leaf(index, prefix: "single")
        }
        models.append(source)
        if let tabs = root as? TabPageViewController {
            tabs.dataSource = source
            tabs.addBar(primary, at: .top)
            if !nested {
                source.alternate = secondary
                tabs.addBar(secondary, at: .bottom)
            }
            tabs.reloadData()
        } else if let sticky = root as? PageViewController {
            sticky.dataSource = source
            configureHeader(sticky)
            sticky.reloadData()
        }
    }

    private func makeInner(section: Int) -> UIViewController {
        let inner: UIViewController = mode == .stickyInner ? PageViewController() : TabPageViewController()
        let name = section == 0 ? "A" : "B"
        inner.view.semanticContentAttribute = innerDirection
        // 空列表保留在末端，用于验证内层到边界后的手势交接。
        var pages: [(title: String, listIndex: Int?)] = [("长列表", 0), ("短列表", 1), ("空列表", 2)]
        if mode == .tabs {
            pages.insert(("回弹", nil), at: 2)
        }
        let source = DemoPageSource(names: pages.map { name + " " + $0.title }) { [weak self] index in
            guard let listIndex = pages[index].listIndex else {
                return BounceDemoPage(index: 2, showsBounceSwitch: true)
            }
            return self?.leaf(listIndex, prefix: name) ?? UIViewController()
        }
        models.append(source)
        if let tabs = inner as? TabPageViewController {
            // 先准备内页；共享标题在父层提交这个内层分页器后挂载。
            tabs.dataSource = source
            tabs.delegate = source
            source.didSelect = { [weak self] in
                guard let outer = self?.pager as? PageViewController, outer.selectedIndex == section else {
                    return
                }
                // 页面提交后按原策略重新发现列表，同时尊重业务的显式绑定与 .unbound。
                outer.rediscoverScrollView(forPageAt: section)
            }
            tabs.reloadData()
            let bar = TabBar()
            tabs.addBar(bar, at: .navigationItem(item: navigationItem))
        } else if let sticky = inner as? PageViewController {
            sticky.dataSource = source
            configureHeader(sticky)
            sticky.reloadData()
        }
        return inner
    }

    private func configureHeader(_ controller: PageViewController) {
        controller.headerView = DemoHeaderView()
        controller.layout = PageLayout(headerHeight: 220)
    }

    private func leaf(_ index: Int, prefix: String) -> UIViewController {
        if !nested, index == 3 {
            return BounceDemoPage(index: 2, showsBounceSwitch: true)
        }
        let page: UIViewController = !nested && index == 2 ? DemoPlain() : DemoList(count: [100, 3, 0][index])
        page.view.accessibilityIdentifier = "tabpage." + prefix + "." + String(index)
        return page
    }

    private func directionMenu(inner: Bool) -> UIMenu {
        let choices: [(String, UISemanticContentAttribute)] = [
            ("继承", .unspecified),
            ("LTR", .forceLeftToRight),
            ("RTL", .forceRightToLeft)
        ]
        return UIMenu(title: inner ? "内层方向" : "分页方向", children: choices.map { title, direction in
            UIAction(title: title) { [weak self] _ in
                guard let self, let pager else {
                    return
                }
                if inner {
                    innerDirection = direction
                    for child in pager.children {
                        child.view.semanticContentAttribute = direction
                        child.view.setNeedsLayout()
                    }
                } else {
                    outerDirection = direction
                    pager.view.semanticContentAttribute = direction
                    pager.view.setNeedsLayout()
                    pager.children.forEach { $0.viewIfLoaded?.setNeedsLayout() }
                }
            }
        })
    }

    private func options() -> UIMenu {
        var actions: [UIMenuElement] = [directionMenu(inner: false)]
        if nested {
            actions.append(directionMenu(inner: true))
            actions += Mode.allCases.map { choice in
                UIAction(title: choice.rawValue) { [weak self] _ in
                    self?.mode = choice
                    self?.buildPager()
                }
            }
        } else {
            actions += ["顶部", "底部", "导航标题", "自定义铺满", "自定义约束"].enumerated().map { index, title in
                UIAction(title: title) { [weak self] _ in
                    guard let self, let tabs = pager as? TabPageViewController else {
                        return
                    }
                    customHost.isHidden = index < 3
                    let location: TabPageViewController.BarLocation
                    switch index {
                    case 0: location = .top
                    case 1: location = .bottom
                    case 2: location = .navigationItem(item: navigationItem)
                    case 3: location = .custom(view: customHost, layout: nil)
                    default:
                        location = .custom(view: customHost) { bar in
                            guard let host = bar.superview else {
                                return
                            }
                            bar.translatesAutoresizingMaskIntoConstraints = false
                            NSLayoutConstraint.activate([
                                bar.centerXAnchor.constraint(equalTo: host.centerXAnchor),
                                bar.centerYAnchor.constraint(equalTo: host.centerYAnchor),
                                bar.widthAnchor.constraint(equalTo: host.widthAnchor, multiplier: 0.8),
                                bar.heightAnchor.constraint(equalToConstant: 44)
                            ])
                        }
                    }
                    tabs.addBar(primary, at: location)
                }
            }
        }
        return UIMenu(children: actions)
    }
}

@MainActor
private final class DemoPageSource: TabPageViewControllerDataSource, PageViewControllerDataSource,
TabPageViewControllerDelegate {
    var didSelect: (() -> Void)?
    func pageViewController(
        _ controller: TabPageViewController,
        didScrollToPageAt index: Int,
        direction: TabPageViewController.NavigationDirection,
        animated: Bool
    ) {
        didSelect?()
    }

    let names: [String]
    let makePage: (Int) -> UIViewController
    weak var alternate: TabBar?

    init(names: [String], makePage: @escaping (Int) -> UIViewController) {
        self.names = names
        self.makePage = makePage
    }

    func numberOfPages(in pageViewController: PageViewController) -> Int {
        names.count
    }

    func pageViewController(
        _ pageViewController: PageViewController,
        identifierForPageAt index: Int
    ) -> AnyHashable {
        names[index]
    }

    func pageViewController(
        _ pageViewController: PageViewController,
        viewControllerAt index: Int
    ) -> UIViewController {
        makePage(index)
    }

    func pageViewController(
        _ pageViewController: PageViewController,
        tabBarItemAt index: Int
    ) -> TabBarItem {
        TabBarItem(title: names[index])
    }

    func numberOfPages(in pageViewController: TabPageViewController) -> Int {
        names.count
    }

    func pageViewController(
        _ pageViewController: TabPageViewController,
        identifierForPageAt index: Int
    ) -> AnyHashable {
        names[index]
    }

    func pageViewController(
        _ pageViewController: TabPageViewController,
        viewControllerAt index: Int
    ) -> UIViewController {
        makePage(index)
    }

    func pageViewController(
        _ pageViewController: TabPageViewController,
        tabBarItemAt index: Int
    ) -> TabBarItem {
        TabBarItem(title: names[index])
    }

    func pageViewController(
        _ pageViewController: TabPageViewController,
        itemFor bar: TabBar,
        at index: Int
    ) -> TabBarItem? {
        bar === alternate ? TabBarItem(title: "前往" + names[index]) : nil
    }
}
