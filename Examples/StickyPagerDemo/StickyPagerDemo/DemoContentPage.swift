import UIKit

/// 两种分页演示共用相同的页面标识和内容，每次挂载都创建独立的子控制器。
enum DemoContentPage: String {
    case grid, list, short, empty, plain, asynchronous = "async"
    case hot, recommended, following, weekly, saved, compositional, topics
    case longList, bounce

    static let standard: [Self] = [
        .grid,
        .list,
        .short,
        .empty,
        .plain,
        .asynchronous,
        .hot,
        .recommended,
        .following,
        .weekly,
        .saved,
        .compositional,
        .topics
    ]

    var title: String {
        switch self {
        case .grid: "网格"
        case .list: "列表"
        case .short: "短列表"
        case .empty: "空列表"
        case .plain: "普通页"
        case .asynchronous: "异步页"
        case .hot: "热"
        case .recommended: "推荐内容"
        case .following: "关注"
        case .weekly: "本周热门精选"
        case .saved: "收藏"
        case .compositional: "组合布局"
        case .topics: "更多专题与活动"
        case .longList: "长列表"
        case .bounce: "回弹"
        }
    }

    @MainActor
    func makeViewController() -> UIViewController {
        switch self {
        case .grid: return DemoGrid()
        case .list:
            if ProcessInfo.processInfo.arguments.contains("--mixed-page") {
                return DemoMixedPage()
            }
            if ProcessInfo.processInfo.arguments.contains("--status-bar-regression") {
                return StatusBarRegressionList(count: 80)
            }
            return DemoList(count: 80)
        case .short: return DemoList(count: 3)
        case .empty: return DemoList(count: 0)
        case .plain: return DemoPlain()
        case .asynchronous: return DemoAsync()
        case .compositional: return DemoCompositional()
        case .hot, .recommended, .following, .weekly, .saved, .topics: return DemoList(count: 10)
        case .longList: return DemoList(count: 100)
        case .bounce: return BounceDemoPage(index: 2, showsBounceSwitch: true)
        }
    }
}
