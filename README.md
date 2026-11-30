# StickyPagerKit

支持 iOS 15+ 的 UIKit 粘性 Header 与横向分页容器。以 Swift Package Manager 分发，使用 Swift tools 6.3、Swift 6 语言模式和主 actor 隔离，不依赖第三方运行时库。

## 代码格式

框架、Demo 和测试共用根目录 [`.swiftformat`](.swiftformat)，已使用 **SwiftFormat 0.64.0** 验证。配置逐项附有中文说明，按 Swift 6.3 工具链与 Swift 6 语言模式处理源码。

API 设计参考 [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/)；4 空格缩进、120 字符目标行宽、参数和语句体换行属于本项目排版约定，不是 Apple 发布的统一格式化配置。仅启用显式列出的排版规则，保留 API、访问控制、声明顺序、`self`、表达式、字面量、分号和注释正文；不启用 SwiftFormat 默认的语法简化规则。

`Package.swift` 已将 [SwiftFormat 官方 SwiftPM Command Plugin](https://github.com/nicklockwood/SwiftFormat/tree/0.64.0/Plugins/SwiftFormatPlugin) 精确锁定到 **0.64.0**。它是开发工具，不链接到框架或 Demo 产品。首次使用需要联网解析依赖并编译工具，无需全局安装 `swiftformat`。

Demo target 在 `Compile Sources` 之前配置了 `SwiftFormat` Build Phase，Debug / Release 构建均自动调用 [Scripts/format.sh](Scripts/format.sh)，直接修复框架、测试与 Demo 的代码格式；格式化失败会使构建失败。该阶段每次构建执行，不依赖输出文件判断是否跳过。仅 Demo target 关闭 `ENABLE_USER_SCRIPT_SANDBOXING`，以允许插件写入源码及 SwiftPM 缓存；脚本使用 macOS SDK 构建宿主工具，避免继承 iOS SDK。

该 Build Phase 属于 Demo target，不是 Swift Package 的构建插件；单独构建框架不会自动运行它。Xcode 可先编译 Package 依赖，再执行 Demo 的阶段；若需要在整个依赖图开始构建前完成格式化，先手动运行下方脚本。

在仓库根目录使用支持 Swift tools 6.3 的 Xcode 工具链执行：

```sh
# 手动格式化框架、测试、独立 Demo 和 Package 清单。
Scripts/format.sh

# 只检查，不修改源码。
Scripts/format.sh --lint
```

脚本调用 `swift package -c release plugin --allow-writing-to-package-directory swiftformat`，以 Release 配置编译格式化工具；不改变应用的构建配置。官方插件默认只遍历 Package 源码 target，因此脚本选择 `StickyPagerKit`，并显式补入 `Examples`、`Tests` 与 `Package.swift`，一次覆盖整个仓库的自有 Swift 源码。`--allow-writing-to-package-directory` 用于满足插件声明的写入权限；是否实际修改代码由 `--lint` 控制。需要指定本机工具链时，可在命令前设置 `DEVELOPER_DIR`，例如 `/Applications/Xcode-26.6.app/Contents/Developer`。

也可以使用 [SwiftFormat 官方发布的 0.64.0 命令行工具](https://github.com/nicklockwood/SwiftFormat/releases/tag/0.64.0)：

```sh
# 确认使用已验证的工具版本。
swiftformat --version

# 格式化框架、Demo、测试和 Package 清单。
swiftformat Package.swift Sources Tests Examples --config .swiftformat --cache ignore

# 只检查，不写入源码；退出码 0 表示符合配置。
swiftformat Package.swift Sources Tests Examples --config .swiftformat --cache ignore --lint
git diff --check
```

使用独立 CLI 只修改部分文件时，将其输入路径替换为对应 Swift 文件即可。配置排除依赖、生成源码、构建缓存、验证产物和 `xcuserdata`。升级 SwiftFormat 后需同步 Package 的精确版本与 `.swiftformat` 的最低版本，并重新检查 diff 和验证构建；独立 CLI 的实际版本仍需自行确认。

## 快速开始

从带前缀的版本升级时，移除 StickyPagerKit 类型名开头的 `SP`，例如将 `SPPageViewController` 改为 `PageViewController`、`SPTabBarItem` 改为 `TabBarItem`。自定义标签内容通过 `UICellConfigurationState.selectionProgress` 读取原 `spSelectionProgress`。遇到同名类型时可用模块名限定，例如 `StickyPagerKit.TabBar`。

已有 UI 自动化脚本也需要移除框架无障碍标识符开头的 `sp.`。分页滚动视图用 `pages`，标签栏列表用 `tabBar.collection`，标签按钮按逻辑索引用 `tab.0`、`tab.1` 等。指示器、两侧附件和标签内容宿主分别用 `tabBar.indicator`、`tabBar.leadingAccessory`、`tabBar.trailingAccessory` 和 `tab.visualHost`。

`TabBarItem` 和 `TabBarAppearance` 的新归档使用 `title`、`indicatorColor`、`indicatorLayout` 等无前缀字段。开发阶段如已缓存旧版标签归档，请用当前版本重新生成。

将当前仓库作为本地或 Git Swift Package 添加到应用，链接 `StickyPagerKit` 产品。所有容器操作都在主 actor 上进行。

```swift
import UIKit
import StickyPagerKit

@MainActor
final class PagesController: PageViewController, PageViewControllerDataSource {
    private let ids = ["posts", "favorites"]

    override func viewDidLoad() {
        super.viewDidLoad()
        dataSource = self
        let header = UILabel()
        header.text = "我的页面"
        header.textAlignment = .center
        headerView = header
        layout = PageLayout(headerHeight: 220)
        reloadData()
    }

    func numberOfPages(in pageViewController: PageViewController) -> Int { ids.count }

    func pageViewController(_ pageViewController: PageViewController,
                            identifierForPageAt index: Int) -> AnyHashable { ids[index] }

    func pageViewController(_ pageViewController: PageViewController,
                            tabBarItemAt index: Int) -> TabBarItem {
        TabBarItem(title: index == 0 ? "作品" : "收藏")
    }

    func pageViewController(_ pageViewController: PageViewController,
                            viewControllerAt index: Int) -> UIViewController {
        let controller = UIViewController()
        let scrollView = UIScrollView()
        scrollView.contentSize = CGSize(width: 1, height: 1500)
        controller.view = scrollView
        return controller
    }
}
```

独立父控制器中的完整 containment 接入见 [MinimalIntegration.swift](Examples/StickyPagerDemo/StickyPagerDemo/MinimalIntegration.swift)，该文件参与 Demo 构建。数据源返回未归属于其他父控制器的页面；容器负责加载视图、添加子控制器及 appearance 转发。

## 独立的横向标签分页

选择 `TabPageViewController` 可以使用全尺寸子页面和任意数量的标签栏。它直接继承 `UIViewController`，数据源和代理分别为 `TabPageViewControllerDataSource`、`TabPageViewControllerDelegate`，均为弱引用。业务列表自行处理纵向滚动。迁移 Tabman 页面时，改用本库的 `TabBar`、`TabBarItem`，以稳定页面 ID 驱动重载、复用和选中状态。

```swift
@MainActor
final class Channels: TabPageViewController, TabPageViewControllerDataSource {
    private let channels = ["关注", "推荐"]
    private let channelsBar = TabBar()

    override func viewDidLoad() {
        super.viewDidLoad()
        dataSource = self
        addBar(channelsBar, at: .top)
        reloadData()
    }

    func numberOfPages(in controller: TabPageViewController) -> Int { channels.count }
    func pageViewController(_ controller: TabPageViewController, identifierForPageAt index: Int) -> AnyHashable {
        channels[index]
    }
    func pageViewController(_ controller: TabPageViewController, viewControllerAt index: Int) -> UIViewController {
        UITableViewController(style: .plain)
    }
    func pageViewController(_ controller: TabPageViewController, tabBarItemAt index: Int) -> TabBarItem {
        TabBarItem(title: channels[index])
    }
}
```

- `.top` 和 `.bottom` 从本层安全区边缘向内排列。用 `setBarSizing(_:for:)` 指定固定高度、随内容测高或隐藏。子页根视图与容器等宽等高；普通控件约束到子页的 Safe Area，根列表可沿用 UIKit 自动 inset。目标页开始横向入屏时，容器转发出现事件并结算安全区。处于列表顶部的首行在翻页过程中与顶部栏底边对齐。容器只处理横向分页，列表自身处理纵向滚动和回弹。关闭 `automaticallyAdjustsChildInsets` 后仍可读取 `barInsets` 或使用 `barLayoutGuide`。
- `.navigationItem(item:)` 接受实际展示标题的导航项，例如业务父控制器的 `navigationItem`。框架使用独立的标题容器承载标签栏。`.custom(view:layout:)` 在闭包为 nil 时将栏四边贴合宿主。两种外部位置的子页额外 inset 均为零。
- 传入同一条栏可移动位置；`removeBar(_:)` 解除注册。多个栏共享页索引，可通过数据源的 `itemFor:at:` 为指定栏提供不同 Item。只有发起点击的栏收到该次点击回调。
- `TabPageViewControllerDelegate` 提供开始、连续位置、完成、取消、重载五类事件。位置用页作为单位，`CGPoint.x = 1.5` 表示第 1、2 个逻辑索引之间；`y` 为零。`forward`／`reverse` 随逻辑索引增减。重载回报当前控制器和索引，空数据两者均为 nil。
- 嵌套时直接返回内层分页器。各层拥有独立的稳定 ID、选中状态和有效布局方向。横向拖动按实际滚动边界交接，RTL 保留逻辑索引。将它放入粘性分页器时，可在内页的 `didScrollToPageAt` 回调里调用外层已有的 `rediscoverScrollView(forPageAt:)`。自动绑定会发现新显示的列表，显式绑定与 `.unbound` 继续按业务设置生效。两种混合组合的可运行示例见 [TabPageDemo.swift](Examples/StickyPagerDemo/StickyPagerDemo/TabPageDemo.swift)。
- Demo 首页的「标签分页 · 无嵌套」和「标签分页 · 嵌套」提供四种安装位置、方向切换、共享导航标题和混合嵌套示例。「系统容器演示」也复用这两个页面，可切换系统标签并核对页面选择和系统栏安全区。无嵌套分页和专题 A、B 中的内层标签分页都通过数据源直接创建「打开演示」的全部 13 个子页面，包括网格、异步替换滚动视图和组合布局。两种分页器共用页面定义，每个宿主独立创建子控制器。「长列表」和「回弹」是标签分页额外提供的示例；嵌套模式把空列表放在末端，方便测试手势交接。无嵌套的「回弹」、双层标签分页的「A 回弹」和「B 回弹」都复用原粘性分页 Demo 的短内容子控制器 `BounceDemoPage`。进入「系统容器演示 → 嵌套分页」，在任一专题的回弹页下拉，可观察当前内页的原生 `UIScrollView` 回位时，导航标题中的内栏和正文上方的外栏各自保持原位。关闭「允许下拉回弹」即可对照同一页面的表现。

## Demo

打开 [StickyPagerDemo.xcodeproj](Examples/StickyPagerDemo/StickyPagerDemo.xcodeproj)，选择共享 scheme `StickyPagerDemo`，选择 iOS 模拟器并运行。真机运行需自行在 Xcode 中配置 Team。

从首页选择「打开演示」会进入原有导航栈。选择「系统容器演示」会全屏打开 `UITabBarController → UINavigationController → DemoPager`，其中 `DemoPager` 是 `PageViewController` 的子类。系统标签包括「联动演示」「布局说明」「标签分页」「嵌套分页」，各自持有导航控制器，均可通过「关闭」回到首页。实现见 [DemoSystemContainer.swift](Examples/StickyPagerDemo/StickyPagerDemo/DemoSystemContainer.swift)。

系统容器场景把状态移到导航栏并隐藏原有底部工具栏，便于观察系统 Tab Bar 的安全区域贡献。Header 背景及子页面根视图仍延伸到容器边界，组件标签栏在顶部安全区域下缘吸顶；列表保留 UIKit 自动 `adjustedContentInset` 和滚动指示器安全区域处理，不手动叠加系统栏高度。系统标签控件可位于底部、iPad 顶部或 Duo 侧边，布局与验证以实际安全区域和控件 frame 为准，不仅凭设备方向推断其位置。「页面」菜单仍可切换 Header 类型、高度和页面配置。

- 网格、长列表、短列表、空列表、普通页面和可动态创建滚动视图的异步页面。
- “收藏”与“更多专题与活动”之间的“组合布局”标签使用 `UICollectionViewCompositionalLayout`：包含 `.continuous`、`.groupPaging` 横向 Section 和 30 项纵向内容；也可从“页面 → 组合布局 · 嵌套滚动”直接进入。
- 导航栏 `Header` 切换 UIView / UIViewController，`高度` 切换 220 / 300。
- `页面` 菜单可重排、删除、添加或清空页面。
- 列表原生下拉刷新，底部状态显示当前页、Header 类型和高度。
- 返回上一级可检查系统交互式返回；启动参数 `--rtl` 可切换 Demo 到 RTL。
- 嵌套横向 Section 尚有可滚动空间时优先处理内部滚动；到达起点／终点后，下一次向外横滑切换相邻标签。手势归属在开始时判定，一次从内部开始的拖动不会在中途突然转为分页；容器也已到首尾时保留内部弹性滚动。
- 启动参数 `--open-demo --compositional` 可直接打开组合布局页。横向卡片用于检查 Section 内部滚动及两端边界，纵向内容区域用于检查 Header 联动和容器横向分页。`CompositionalGestureTests` 通过真实触摸、内部布局偏移及分页轨迹验证这些行为。

工程由 XcodeBuildMCP 创建，使用 `PBXFileSystemSynchronizedRootGroup` 文件系统同步分组。Demo 工程包含 `StickyPagerDemo`（应用）、`StickyPagerDemoTests`（Demo 单元测试）和 `StickyPagerDemoUITests`（UI 测试）三个 target，分别对应同名文件夹；已关联目录中的新文件通常自动参与所属 target，具体以目录关联和成员排除配置为准，无需逐文件添加引用。新增 target 或调整目录与 target 的关联时仍需更新工程配置。应用通过本地 Package 依赖链接 `StickyPagerKit`，共享 scheme `StickyPagerDemo` 使用应用 target 进行构建和运行，其 Test Action 配置了两个测试 target：`StickyPagerDemoTests` 和 `StickyPagerDemoUITests`。库测试位于根目录 `Tests/StickyPagerKitTests`，由根目录 `Package.swift` 独立管理；不要将库测试源码加入 Demo 的任何 target，也不要将 `StickyPagerKitTests` 加入 Demo scheme。应用、Demo 单元测试和 UI 测试使用的 `.xcconfig` 位于 Demo 的 `Config` 目录。

## 公开接口

| 接口 | 用途 |
| --- | --- |
| `PageViewController` | 容器入口，可直接使用或继承 |
| `PageViewControllerDataSource` | 页面数量、唯一稳定标识、控制器和标签数据 |
| `PageViewControllerDelegate` | 横向分页的开始、连续位置、完成、取消和重载，以及选中项、分页进度和 Header 状态 |
| `PageLayout` | Header 总高度、保留高度、标签栏高度 |
| `HeaderState` | `expanded`、`collapsing`、`collapsed` |
| `TabBar` / `TabBarItem` | 可滚动标签栏与继承 UIBarItem 的动态标签对象 |
| `TabBarVisualStyle` | 与业务内容和布局独立的淡化、缩放、连续颜色与指示器拉伸预设 |
| `TabBarAnimationStyle` | 程序选择的平滑／弹簧运动方式，独立于视觉预设 |
| `TabBarContentDelegate` / `TabBarContent` / `TabBarContentItem` / `TabBarContentContext` | 自定义标签 UI 的配置、尺寸、单项快照及显式环境 |

数据源和代理均为弱引用；需要由业务方持有。选择与分页事件代理提供默认实现；自定义内容代理需要实现内容提供方法。

- `headerView` / `headerViewController`：互斥，设置新内容替换旧内容。设置当前入口为 nil 清空 Header；无 Header 时不保留可折叠区域，标签栏直接停在顶部安全区域边缘。
- `layout`：默认高度为 0、0、44；负数和非有限数归一化，保留高度不超过总高度。
- `headerHeight`：从容器顶部算起的 Header 总高度，包含顶部安全区域。Header 背景铺到容器顶边及左右边界；内部文字和按钮可使用 Header 自身的 `safeAreaLayoutGuide` 避让系统栏。容器全屏延伸时，初始化 Header 即从屏幕顶部开始。
- `minimumHeaderHeight`：Header 完全折叠后仍显示的高度。默认 `0`，标签栏停在容器顶部安全区域边缘（导航容器内即导航栏下方）；只有需要保留部分 Header 时才设置非零值。Demo 和快速接入示例使用 `0`。
- `selectedIndex` 和 `selectedViewController` 分别返回已提交选中的逻辑索引和内容控制器。两者均为只读，无选中页时返回 `nil`。动画切页期间仍指向原页，切页完成后才更新。
- `setSelectedIndex(_:animated:)`：越界请求忽略。相邻选择在 `animated: true` 时滚动切页；非相邻选择直接显示目标页，不加载或滚过中间页，仅标签栏执行同步动画。新请求取消未完成的旧转场；已经直达并提交的页面会正常发送一次选中回调。`animated: false` 同时关闭内容页和标签栏动画。
- `isPagingEnabled` 默认开启。设为 `false` 可关闭横向滑动切页，仍可点击标签或调用 `setSelectedIndex(_:animated:)` 切页。
- `automaticallyAdjustsChildInsets` 默认开启，由容器为子页避让本层标签栏。设为 `false` 时，业务自行处理标签栏遮挡。
- `maximumCachedPageCount`：默认 3，最小有效值为 1；转场期间保护当前页、目标页及最多两个可见中间页，允许暂时超过限制。
- `reloadData()`：同步读取完整快照，稳定标识相同则复用已有控制器。可以在 `viewDidLoad()` 中调用。容器同步确定选中页，待视图进入窗口后再布局列表单元格。
- `setScrollView(_:forPageAt:)`：指定页面视图树内的滚动视图；nil 恢复自动发现。
- `setScrollViewBinding(_:forPageAt:)`：设置 `.automatic`、`.unbound` 或 `.explicit(scrollView)`；未加载页也在首次绑定前应用。
- `rediscoverScrollView(forPageAt:)`：按已有选择重新检查列表，不取消明确不绑定或显式指定。

### PageViewControllerDelegate 分页事件

- `willScrollToPageAt` 在目标页确定时调用，此时 `selectedIndex` 仍指向起始页。成功切换后，`didScrollToPageAt` 回报已提交的目标页。拖回原页或转场被替换时，`didCancelScrollToPageAt` 同时回报取消的目标索引和保留的选中索引。
- `didScrollTo` 提供以页为单位的逻辑位置。例如 `CGPoint(x: 1.5, y: 0)` 表示位于索引 1 和 2 的中间。开始与完成事件的方向按起点和目标计算，连续位置事件的方向按前后两次位置计算，RTL 下同样遵循逻辑索引。`animated` 表示内容页使用程序化滚动动画，手势分页和非相邻直达均为 `false`。
- `didReloadWith` 在每次应用有效快照后回报当前控制器和索引。空快照回报两个 `nil`，重复标识的快照被拒绝时保留原状态。
- 原有 `didSelectPageAt`、`didScrollFrom:to:progress:` 和 `didChangeHeaderState` 继续可用。所有代理方法均有默认实现。

### 标签内容、选择与外观

| 类型 | 基类／形态 | 职责 |
| --- | --- | --- |
| `TabBar` | `UIView` | 自绘、可滚动、分页进度联动 |
| `TabBarItem` | `UIBarItem` | 标签内容、对象身份、动态更新 |
| `TabBarAppearance` | `UIBarAppearance` | 栏背景、阴影、选中标识、复制与安全归档 |
| `TabBarItemAppearance` | `struct` | 状态外观集合 |
| `TabBarLayoutConfiguration` | `struct` | 项宽策略、整组对齐、间距与外围留白 |
| `TabBarDefaultContentLayout` | `struct` | 内置图文排列、内部留白、图标尺寸与最小高度 |
| `TabBarItemStateAppearance` | `struct` | 单个状态的文字、图标和角标样式 |

`UIBarItem` 是抽象基类，本库显式实现其属性存储、变更通知和归档；Item／State 外观不负责栏背景，因此不继承 `UIBarAppearance`。

`TabBarItem` 是 `@MainActor final class`，继承 `UIBarItem`，按对象身份区分标签。沿用基类的可选 `title`、`image`、`tag`、`isEnabled`、状态文字属性及无障碍属性，增加 `selectedImage`、`badgeValue`、`badgeColor`、`standardAppearance`。修改属性后自动刷新所有宿主，无需重载页面。宿主采用弱引用；同一对象可用于多个标签栏，同一个栏内不允许重复对象。它不再具有值语义，属性读写均受 `MainActor` 隔离。

```swift
let favorites = TabBarItem(
    title: "收藏",
    image: UIImage(systemName: "star"),
    selectedImage: UIImage(systemName: "star.fill")
)
favorites.badgeValue = "12" // nil 隐藏，空字符串显示圆点
let tabs = TabBar()
tabs.items = [TabBarItem(title: "推荐"), favorites]
tabs.selectedItem = favorites
favorites.title = "我的收藏" // 自动更新标题和布局
```

默认角标采用顶部尾端悬浮布局：上下图文以图标为定位基准，纯文字与横向图文以整体内容为基准；LTR 显示在右上角，阿拉伯文等 RTL 界面镜像到左上角，方向由布局环境决定，与角标字符串的语言无关。数字、`99+` 和“上新”等中文短文本按实际字体测量并居中显示，宽度至少等于高度，多字符自然扩展为胶囊。框架优先使用标签原有留白，空间不足时对称扩展理想宽度，保持图文居中；角标不计入指示器的内容区域。`nil` 隐藏、空字符串显示圆点的语义不变。自定义 `UIContentConfiguration` 仍自行绘制角标，框架仅提供 Item 的无障碍值回退，不额外叠加默认角标。

`items` 可以直接设置，也可调用 `setItems(_:)`；重复对象导致整次更新被拒绝。重排按对象身份保留选择，选中对象被移除则清空。`selectedItem` 可以设为 nil；不属于 items 的对象会被拒绝并保留原选择。`selectedIndex` 是只读索引映射；索引选择方法仍作为便利入口保留。`setSelectedIndex(nil, animated:)` 明确清空选择；负数或越界索引忽略，保留选择、滚动、动画及分页进度。分页容器的 `setSelectedIndex(_:animated:)` 和稳定页面 ID 规则不变。

`delegate` 是弱引用，必须由业务方持有。`tabBar(_:shouldSelect:)` 可以否决标签点击；`tabBar(_:didSelect:)` 只在标签点击成功提交后调用，重复点击当前项也通知一次。程序化选择不会发送标签栏代理事件。独立标签栏自行提交选择；嵌入 `PageViewController` 后由容器在切页完成时提交，取消、中断、重载或替换栏会废弃旧点击请求。切页动画尚未结束时，连续点击同一目标标签会沿用当前动画，不回到旧页重新开始，完成后只提交一次点击回调；点击其他标签仍可取消并接管转场。程序化 `setSelectedIndex(_:animated:)` 保持新请求接管语义，包括 `animated: false` 的立即切换。页面手势和程序化切页由 `PageViewControllerDelegate` 报告。视觉选中样式与逻辑提交分开：容器接受点击后立即显示目标标签的选中外观；分页拖动到达 50% 时预览目标项，退回阈值以下恢复起始项；取消或重载恢复已提交项。容器提交页面时更新 `selectedIndex` 和无障碍选中标记，并发送 `didSelectPageAt`。视觉预览本身不触发选中回调。`isEnabled = false` 仅禁止点击和无障碍激活，不阻止滑动或程序化进入对应页面。

`TabBarAppearance` 继承 `UIBarAppearance`，复用背景材质、颜色、图片、阴影和三种 configureWith…Background 方法，支持 NSCopying 与 NSSecureCoding；`TabBarItemAppearance`、`TabBarItemStateAppearance` 保持主线程值类型。赋值给栏或 Item 时复制 Appearance，后续修改原对象不会影响宿主；通过宿主的 `standardAppearance` getter 修改当前实例或嵌套状态会立即刷新。选中 Item 的 `standardAppearance` 非 nil 时覆盖栏级外观，取消覆盖后回退到栏级设置。Item 的 `setTitleTextAttributes(_:for:)` 支持 font、foregroundColor、shadow，并优先于相应外观状态；未配置的状态使用 normal 属性。

```swift
let appearance = TabBarAppearance()
appearance.configureWithOpaqueBackground() // 也可使用默认材质或透明背景配置
appearance.backgroundColor = .secondarySystemBackground
tabs.standardAppearance = appearance // 复制配置，不共享可变外观

tabs.defaultContentLayout.imagePlacement = .automatic
tabs.tintColor = .systemBlue // 默认选中文字和模板图标跟随 tintColor
// 显式外观可覆盖默认颜色：
tabs.standardAppearance.itemAppearance.selected.titleColor = .systemPurple
tabs.indicatorStyle = .capsule
```

默认频道型组合使用 `.leading` 排列和 `.underline` 指示器，首尾各保留 16 pt 滚动留白。内置选中标题默认使用与普通态同字号的 semibold，继续适配 Dynamic Type；显式 Item 字体属性或 Appearance 状态字体优先。各状态最大测量尺寸参与 Item 布局，避免切换字重挤动相邻项。选择仍沿用尽量居中的滚动规则。

### 标签布局与默认尺寸规范

`TabBar.layoutConfiguration` 是标签组布局的统一值类型配置。项宽策略 `itemSizing` 与整组 `alignment` 独立；默认 `.content` + `.leading`。

| 项宽策略 | 分配规则 |
| --- | --- |
| `.content` | 使用内容理想宽度，遵守最小宽度和可选的 `maximumItemWidth`。 |
| `.equal` | 扣除留白和间距后均分可用宽度；不小于 `minimumItemWidth`，必要时横向滚动。 |
| `.balanced` | 先满足较宽项，再把余量均分给较窄项；保留原 `.automatic` 的连续分配算法。 |
| `.fixed(width)` | 所有项使用指定宽度与 `minimumItemWidth` 的较大值，超宽时横向滚动。 |

`alignment` 支持 `.leading`、`.center`、`.trailing`，仅对未填满视口的剩余空间生效。RTL 镜像视觉排列和逻辑边距，索引不变。选中项仍尽量滚动到视口中央；组对齐不改变选中滚动策略。空列表不因留白单独产生滚动。

```swift
var layout = tabs.layoutConfiguration
layout.itemSizing = .content
layout.maximumItemWidth = 160
layout.minimumItemWidth = 44
layout.alignment = .center
layout.itemSpacing = 12
layout.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)
tabs.layoutConfiguration = layout // 一次应用整组配置，避免中间布局

// 固定项宽与末尾对齐可独立组合。
layout.itemSizing = .fixed(80)
layout.alignment = .trailing
tabs.layoutConfiguration = layout
```

布局先从栏宽扣除左右安全区域与附件，再扣除配置中的水平留白和项间距。`maximumItemWidth` 只影响 `.content`，小于最小宽度时以最小宽度为准；其他策略保留该配置但不使用它。最小项宽默认 44，间距默认 0；负数归零，非有限最小宽度回退到 44、非有限间距归零、非有限最大宽度视为不限。固定宽度非有限时回退到 44。有限长度最多 1,000,000 pt。

自定义自动内容先求理想宽度，再按最终分配宽度测高。`.balanced` 和 `.equal` 在首选测量阶段尝试视口内的宽度；`.content` 和 `.fixed` 先取自然宽度，随后由统一分配器限制。`.equal`、`.fixed` 和设置上限的 `.content` 要求内容支持压缩或换行，业务 required 最小宽度不会撑开最终 Cell。内置长标题在这些策略下截断；显式 `TabBarContent.size` 仍是理想尺寸覆盖，不是最终 Cell 尺寸。

`defaultContentLayout` 只控制内置图文及回退项，不影响自定义内容内部布局：

```swift
var content = tabs.defaultContentLayout
content.imagePlacement = .inline // automatic / stacked / inline
content.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
content.minimumHeight = 32
content.iconSize = CGSize(width: 20, height: 20)
content.imageTitleSpacing = 8
tabs.defaultContentLayout = content
```

默认内部留白为上下各 11、左右各 16 pt，最小内容高度 44 pt，图标区域 24 × 24 pt，图文间距 4 pt。图标保持比例；任一图标尺寸分量为零时隐藏图标，不生成零尺寸图片。非对称内部留白同时作用于测量与按钮布局。角标按配置后的尾端留白计算额外宽度。字体仍来自 Appearance，按 Dynamic Type 缩放并预留普通、选中、禁用状态中的最大尺寸。数值归一化沿用有限长度上限；非有限高度、图标尺寸、间距分别恢复默认值，非法 inset 分量归零。较小的 Item 不额外扩大点击区域。

图标光栅化最多使用 1024 × 1024 像素，避免极大逻辑尺寸申请过大的位图；正常尺寸保持默认屏幕分辨率。通过 renderer 的每点像素比例保留逻辑尺寸和宽高比，见 [Apple 的 scale 说明](https://developer.apple.com/documentation/uikit/uigraphicsimagerendererformat/scale)。

### 栏高策略与布局所有权

容器通过 `PageLayout.tabBarSizing` 决定实际栏高：

```swift
pager.layout.tabBarSizing = .content(minimum: 44) // 默认，随内容或附件增高
pager.layout.tabBarSizing = .fixed(44)           // 固定高度，超出内容在栏内裁切
pager.layout.tabBarSizing = .hidden              // 隐藏并移除对应安全区域贡献
pager.layout.tabBarSizing = .content(minimum: 0) // 无宿主高度下限，仍按内容测量
```

内容策略的最终高度为 `max(minimum, 标签内容所需高度 + 外围上下留白, 两端附件理想高度)`。内置内容另有 `defaultContentLayout.minimumHeight`，自定义内容不承担该下限。固定策略不随内容增高；自定义视图保持至少其测得的理想高度，顶部对齐并裁切到 Item 内，恢复足够栏高后显示完整内容。点击与无障碍入口仍只覆盖实际 Item 区域，外围上下留白不包含在裁切区域内。隐藏策略不请求容器高度测量。独立标签栏由宿主调用 `sizeThatFits(_:)` 取得建议高度并设置 frame，不读取分页容器配置。

容器负责整栏 frame、Header 吸顶位置及页面安全区域贡献；标签栏负责 Item、附件和指示器的内部几何；自定义内容负责自己的内部视图。背景和分隔线继续铺满栏宽，交互内容避让左右安全区域。

Demo Header 的品牌名单行显示并按可用宽度缩放，说明文字独立换行，两者继续响应 Dynamic Type。“高度”按钮的 220／300 pt 是演示内容的高度下限。大字号时，Demo 按实际文字高度加顶部安全区域自动增高；字号恢复或旋转后重新测量，避免文字被标签栏截断。该适配由 Demo 自己负责，框架的 `PageLayout.headerHeight` 仍表示业务指定的 Header 总高度。

### 布局 API 迁移

本轮移除旧的 `ItemPositioning` 与散落的标签组布局属性，迁移对应关系如下。`minimumItemWidth` 保留为配置中独立的公共下限，所有宽度策略使用同一规则。

| 旧入口 | 新入口 |
| --- | --- |
| `itemPositioning = .automatic` | `layoutConfiguration.itemSizing = .balanced` |
| `itemPositioning = .fill` | `layoutConfiguration.itemSizing = .equal` |
| `itemPositioning = .centered` | `.itemSizing = .content`、`.alignment = .center` |
| `itemPositioning = .leading` | `.itemSizing = .content`、`.alignment = .leading` |
| `itemSpacing` / `minimumItemWidth` / `contentInsets` | 同名字段移到 `layoutConfiguration` |
| `standardAppearance.itemAppearance.layout` | `defaultContentLayout.imagePlacement` |
| `layout.tabBarHeight = h` | `layout.tabBarSizing = .content(minimum: h)`；原 0 映射 `.hidden` |

旧 `tabBarHeight` 属性和带该标签的初始化仍作为兼容入口，正值表示最小高度、0 或负值隐藏；读取内容策略返回下限，读取固定策略返回固定值，不表示实际测量高度。`.content(minimum: 0)` 与隐藏明确不同。

布局配置不进入 Appearance 复制或安全归档。图文排列由 `defaultContentLayout.imagePlacement` 控制。Item 的 `standardAppearance` 仍保持“选中时覆盖整栏主题”的现有语义，但不再切换图文排列。本轮保留内容模式、指示器模式和代理入口，以及原有交互回调语义。

Demo 的“页面”与“标签外观 → 配置”均提供“标签布局模式”和“默认内容尺寸”。前者包含均衡、等宽、内容居中、起始／末尾对齐和固定宽度居中；后者提供默认、紧凑和宽松图文。切换布局只更新项宽和对齐，保留间距、附件、方向、内容及当前选择。自定义卡片仍根据等宽策略选择紧凑内容；最终尺寸上下文和自定义几何协议留待后续阶段。

### 运行时属性更新与布局刷新

布局相关属性可在显示后直接修改；框架会按影响范围自动更新测量、布局或渲染，无需重新设置 `items` 或手动调用 `reloadContent()`。需要同步读取最终 frame 时，在修改完成后对标签栏调用 `layoutIfNeeded()`。同一轮属性修改之间即使发生指示器刷新，最终指示器仍按最新 Item frame 定位。

| 属性或输入 | 影响范围 | 刷新方式 |
| --- | --- | --- |
| `layoutConfiguration`、`defaultContentLayout` | Item 宽度分配、位置、滚动范围；上下留白也影响建议栏高 | setter 自动重新测量并安排布局；归一化后相同值不重复刷新 |
| `contentStyle`、`contentDelegate` | 内容配置、理想尺寸和内容指示器区域 | 模式变化或自定义模式下更换代理自动刷新；业务自有数据变化调用 `reloadContent()` |
| `leadingAccessoryView`、`trailingAccessoryView` | 固定附件、剩余标签视口、建议栏高 | 替换自动刷新；已有附件的内容、约束或 `isHidden` 变化调用 `invalidateAccessoryLayout()` |
| Item 的 `title`、`image`、`selectedImage`、`landscapeImagePhone`、`badgeValue`、状态文字属性中的字体 | 内容测量、栏高、Item 几何及内容指示器区域 | 自动通知所有宿主重新测量、配置内容并安排布局 |
| Item 的 `imageInsets`、`landscapeImagePhoneInsets` | 图标绘制及内容配置 | 自动刷新；图标槽位按 `defaultContentLayout.iconSize` 测量 |
| 栏级／所选 Item 的 `standardAppearance`，其中的各状态 `font` | 字体测量、建议栏高及指示器 | 赋值时复制；通过宿主 getter 修改嵌套值也自动刷新 |
| `indicatorStyle`、`indicatorLayoutDelegate`、`indicatorView`、Appearance 的 `indicatorLayout` 全部字段 | 指示器参考区域、对齐、宽高、内缩、偏移、圆角和层级 | 自动重算指示器，不参与标签测量；外部几何数据变化调用 `reloadIndicator()` |
| Appearance 的 `indicatorColor` | 指示器颜色 | 仅刷新渲染，保留选择动画与分页进度 |
| Appearance 的背景和阴影 | 栏背景、材质与阴影；自定义内容也可能据此改变尺寸 | `.standard` 只更新装饰并请求布局，不重新测量标签；阴影图片高度在布局时更新。`.custom` 保留完整内容解析 |
| Item 的 `badgeColor`、无障碍描述和大内容查看属性 | 单项呈现与无障碍信息 | `.standard` 只更新该 Item 当前可见的 Cell，屏幕外项显示时读取最新值，不重新测量标签；`.custom` 保留完整内容解析 |
| `tintColor`，Item 的启用状态，Appearance 的状态颜色 | 内容渲染和交互；自定义内容也可能据此改变尺寸 | 自动更新；通用内容刷新核对实际测量，几何不变时不打断滚动或选择动画 |
| `bounds`／`frame` 尺寸、Safe Area、布局方向、Dynamic Type、相关 traits | 视口、排列、内容尺寸与指示器内容区域 | 使用 UIView 布局／环境回调自动更新；布局方向由 `semanticContentAttribute` 和宿主环境解析 |
| `items`、`selectedItem`／`setSelectedIndex(_:animated:)`、分页进度 | Item 身份及顺序、选中内容状态、指示器端点和滚动目标 | 使用各自更新入口，保持对象身份与原有选择回调语义；Item 的 `tag` 仅为业务标记，不影响布局 |

Item 和 Appearance 的通用属性刷新与间距、留白使用相同的内容更新策略：保留选中对象和分页端点／进度；实际几何变化时，将手动偏移限制到新范围，正在执行的程序选择动画落到已选项；内容及指示器端点几何不变时保留动画与手动偏移。即使 Item 宽度未变，标题内容区域或替换 Appearance 后的指示器几何变化也会使程序动画落到最新选中项，并清除分页接管时保存的旧几何起点。默认内容因 Dynamic Type 等字体／图文布局环境变化而改变几何时，仍重新对齐选中项。“减少动态效果”状态通知会结束正在执行的程序选择动画；单纯的透明度设置通知不打断几何未变的动画。指示器几何配置变更或显式 `reloadIndicator()` 仍按该入口的约定结束程序选择动画并重算当前指示器。未启用指示器时，内容与分页仍正常刷新。

### 内容留白与固定附件

`layoutConfiguration.contentInsets: NSDirectionalEdgeInsets` 默认左右各 16 pt、上下为 0；首尾留白随标签内容滚动，不是固定的视口边距。显式设置 `.zero` 可取消这层留白。内置图文原有的 Item 内边距仍保留，自定义内容也享有这层首尾留白。`leadingAccessoryView` 和 `trailingAccessoryView` 默认 nil。内容留白属于值类型布局配置，附件视图属于独立的运行时扩展，不属于 Appearance，不参与其复制或归档。

```swift
let tabs = pager.tabBar
// 水平首尾留白随标签内容滚动，上下留白参与建议栏高。
tabs.layoutConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16)

let more = UIButton(type: .system)
more.setImage(UIImage(systemName: "line.3.horizontal"), for: .normal)
more.accessibilityLabel = "更多频道"
NSLayoutConstraint.activate([
    more.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
    more.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
])
more.addAction(UIAction { _ in
    // 展示业务频道菜单；可通过 tabs.requestSelection(of:) 请求频道选择。
}, for: .touchUpInside)
tabs.trailingAccessoryView = more

// leadingAccessoryView 同样支持搜索按钮、UILabel 或完整约束的自定义容器。
// 修改已有附件的文字、约束或 isHidden 后，请求重新测量和更新宿主栏高。
more.setTitle("频道", for: .normal)
tabs.invalidateAccessoryLayout()
```

布局先从栏的 bounds 扣除左右 Safe Area，再为两端附件预留空间，其余部分作为标签视口。背景、材质及底部分隔线仍铺满整栏。`contentInsets` 仅作用于标签内容，附件内边距由附件自己配置。水平留白和项间距共同计入滚动宽度；到开头／结尾时显示对应留白，滚动到中间后留白随内容移出视口。上下留白内缩 Item，内置指示器跟随内缩后的 Item／内容区域。负数及非有限 inset 分量归零，每个分量最多 1,000,000 pt。空列表不会因水平留白单独产生滚动或渐隐。

附件通过普通 UIView 承载视图使用 `systemLayoutSizeFitting(UIView.layoutFittingCompressedSize, withHorizontalFittingPriority: .fittingSizeLevel, verticalFittingPriority: .fittingSizeLevel)` 测量。提供固有尺寸、完整的内部约束或显式宽高约束即可；不读取 frame，也不调用 `sizeThatFits(_:)` 回退。没有尺寸依据、测量结果非法（非有限、非正或超过 1,000,000 pt）以及 `isHidden` 的附件按零占位。框架用极低优先级的零尺寸测量约束避免无约束 UIView 返回旧 bounds，业务约束与固有尺寸均优先。测量时临时连接附件与承载视图四边，由承载视图求解，避免配置式 UIButton 的 fitting 重写忽略外加尺寸约束；实际布局解除四边连接以支持裁切。业务自行提供足够的点击区域；示例的 44 pt 是业务最小尺寸，不是库的强制下限。

附件由标签栏强持有，框架管理 frame、承载区域和裁切，不应与其他宿主共享，也不要添加连接附件与标签栏的外部定位约束。同一对象不能同时用于两端，跨端重复赋值会忽略该次操作并保留原状态；替换或移除后旧附件从框架层级移除。正常情况下附件保持理想尺寸并垂直居中；两端理想宽度总和超过安全宽度时，按宽度比例分配不重叠的区域，分别朝逻辑外侧对齐并裁切，标签视口可以缩为零。恢复宽度后恢复正常显示；固定栏高不足时也在栏内裁切，不扩大栏外点击范围。

建议高度为 `max(标签内容高度 + top + bottom, leading 附件高度, trailing 附件高度)`。内容高度使用扣除附件和水平留白后的宽度测量。容器使用 `PageLayout.tabBarSizing`：内容策略测量建议高度，固定策略裁切，`.hidden` 隐藏整个标签栏及附件。候选 `sizeThatFits(_:)` 不修改当前附件 frame、Cell、偏移或指示器。附件内容、内部约束或可见性变化后调用 `invalidateAccessoryLayout()`；替换附件、修改留白、旋转、安全区域和相关 traits 变化由框架安排更新。

#### UI／UX 行为

- 附件固定、标签独立滚动。RTL 下 leading 位于右侧、trailing 位于左侧；逻辑频道索引不变。选中项围绕剩余标签视口的中心对齐，首尾受实际滚动范围限制。
- 标签视口的某一侧还有隐藏内容时，该侧显示透明度渐隐，接近端点连续减弱，到端点消失。附件始终清晰；渐隐适配浅色、深色、透明及材质背景。
- 附件按钮独立处理动作、菜单和无障碍说明，不占用标签索引。点击留白和项间距不会选择标签；附件点击不会自动触发选择或分页回调。业务菜单若要切页，显式调用 `requestSelection(of:)`，保留禁用项和选择代理语义。
- 内容几何变化保留选中 Item：手动偏移限制到新范围，程序选择动画落到选中项，分页按原端点与进度重新定位。无几何变化的刷新不打断动画或手动滚动。旋转、布局方向变化沿用原有对齐策略。
- 附件承载视图不额外成为无障碍元素；按钮名称、动作及 Dynamic Type 适配由业务设置。窄窗口中的裁切不会扩大可点击区域，业务应避免使用过宽附件。

#### Demo 操作

“标签外观”→“配置”和分页 Demo 的“页面”菜单均提供“留白与附件”：可选择无／对称／非对称留白、无／仅搜索／仅更多频道／两端附件，并切换附件文字、高附件和布局方向。“搜索频道”展示本地演示提示；“更多频道”按当前 Item 生成菜单，标题为空时使用无障碍名称（例如纯图标频道“通知”），两者均为空时显示“未命名”。禁用频道不可选，选择可用频道后通过既有 API 切换。没有网络搜索或频道管理持久化。

在 Duo 外屏或较小窗口中，“页面”菜单可能不能一次显示所有操作；在菜单内部上滑即可找到下方的“重排页面”“删除当前页”“清空页面”等选项。返回控件的位置由系统导航容器决定，Duo 上可能出现在侧边；附件按钮和页面菜单不替代系统返回操作。

`--open-gallery --accessories` 直接进入带两端按钮和较多频道的独立示例；`--open-demo --accessories` 进入分页示例。可附加 `--rtl` 或 `--dark`；深色模式应用到整个窗口，让导航栏、菜单与内容保持一致。独立示例还支持 `--narrow-tabs`（将栏宽限制为 240 pt，用于复现内容裁切，不等同于系统分屏）。原有自定义内容、长标题、栏高及隐藏菜单继续可用。UI 验证截图与执行范围见 [Validation/README.md](Validation/README.md)。

### 选中指示器

`TabBar.IndicatorStyle` 定义在标签栏中，包含 `.capsule`、`.underline`、`.custom`、`.none`，默认 `.underline`。它与 `ContentStyle` 独立：两种内置样式直接提供默认布局和颜色；`.custom` 启用几何代理与自定义视图；`.none` 表示不使用指示器，跳过几何计算和渲染，不调用自定义扩展点，标签选择、文字状态和分页照常工作。

未显式覆盖时，胶囊在标签四周内缩 4 pt，使用 `.tertiarySystemFill`；默认线条与当前标题等宽、在 Item 底部对齐、高 3 pt，颜色跟随 `TabBar.tintColor`；纯图标项回退到图标区域，自定义内容使用 `indicatorContentRect` 的水平范围（未声明时回退到整项），并限制到 Item 内。显式 `indicatorLayout = .underline` 与默认频道线条一致，也可使用 `.underline(width: .fixed(20))` 固定宽度并居中对齐文字；固定宽度不受文字宽度限制。同一固定宽度用于所有 Item 时，默认线性插值的分页只移动、不伸缩；显式启用拉伸预设后允许中间帧变宽。自定义模式缺少几何代理时使用布局配置或胶囊几何，缺少视图时使用内置绘制，默认颜色跟随选中文字。切回内置样式或 `.none` 保留自定义对象，但不调用代理或视图更新。

Appearance 的 `indicatorLayout` 和 `indicatorColor` 默认均为 nil，表示采用当前样式的默认值；显式配置优先于样式，切换样式不会清除配置，设回 nil 恢复当前样式默认值。下划线颜色不随 Item 标题属性或 `selected.titleColor` 改变；优先级为显式 `indicatorColor` → 栏 `tintColor`，运行时更新主题色立即生效。指示器是否启用统一由 `TabBar.indicatorStyle` 控制；`.none` 表示不需要指示器，切回其他模式时按当前选择或分页进度恢复显示。

Demo 默认启用“自动匹配内容”：完整卡片和固定栏高下的紧凑卡片仅通过边框及标题颜色表达选择，不叠加下划线；内置图文和纯文字继续使用标题下划线，紧凑自定义文字排除两侧各 12 pt 的内部留白。内置标题按选中态文字布局宽度测量，不计入 Item 留白、图标或角标，也不为贴合字形边缘统一减去固定宽度。应在静止选中态比较宽度，分页过程中仍对两个端点插值。

在“指示器”菜单显式选择下划线、胶囊或自定义视图后，选择会跨内容切换保留；再次选择“自动匹配内容”恢复上述默认规则。卡片显式使用下划线时，对齐可见卡片边界（完整卡片排除左右各 4 pt 的外部留白），固定宽度仍遵守显式配置。Demo 通过现有 `TabBarIndicatorLayoutDelegate` 按最终 Item 几何计算自定义端点，不依赖可见 Cell；框架的内容／指示器独立组合 API 及选中回调时机保持不变。

```swift
// 内置底部线条；nil 颜色始终跟随标签栏的 tintColor。
tabs.indicatorStyle = .underline

// 跟随文字宽度，等价于 .underline(width: .automatic)。
tabs.standardAppearance.indicatorLayout = .underline

// 固定宽度；预设仍是可继续调整的值类型配置。
var underline = TabBarIndicatorLayout.underline(width: .fixed(20))
underline.height = 4
underline.offset.y = -3
underline.cornerRadius = .fixed(1) // .fixed(0) 为直角，.automatic 自动形成圆头。
tabs.standardAppearance.indicatorLayout = underline

// 原地切回文字等宽，保留高度、偏移和圆角。
tabs.standardAppearance.indicatorLayout?.width = .automatic

// 恢复当前样式的默认布局，再切回胶囊。
tabs.standardAppearance.indicatorLayout = nil
tabs.indicatorStyle = .capsule

// 再使用线条，并按业务需要覆盖位置和尺寸。
tabs.indicatorStyle = .underline

// 顶部居中、固定尺寸；只调位置和尺寸无需创建自定义视图。
var layout = TabBarIndicatorLayout()
layout.width = .fixed(24)
layout.height = 4
layout.verticalAlignment = .top
layout.offset.y = 2
layout.cornerRadius = .fixed(2)
tabs.standardAppearance.indicatorLayout = layout

// 跟随实际图文宽度，放在内容下方。
layout.reference = .content
layout.width = .automatic
layout.height = 3
layout.verticalAlignment = .bottom
layout.offset.y = 5
tabs.standardAppearance.indicatorLayout = layout

// 内容背景：负内缩表示外扩。
layout.height = nil
layout.verticalAlignment = .center
layout.offset = .zero
layout.horizontalInset = -6
layout.verticalInset = -3
layout.placement = .background
tabs.standardAppearance.indicatorLayout = layout
tabs.standardAppearance.indicatorColor = .tertiarySystemFill

// 不需要指示器；标签选择与分页继续工作。
tabs.indicatorStyle = .none

// 清除覆盖，再恢复线条预设。
tabs.standardAppearance.indicatorLayout = nil
tabs.standardAppearance.indicatorColor = nil
tabs.indicatorStyle = .underline
```

`indicatorColor = nil` 时，胶囊使用系统填充色；线条直接跟随标签栏 `tintColor`；自定义模式依次使用 Item 的选中文字属性、`itemAppearance.selected.titleColor`、`tintColor`。显式颜色在样式切换时保持。Appearance 的指示器归档配置仅包含 `indicatorColor` 和 `indicatorLayout`。缺少配置时保持 nil，由当前样式提供默认值。指示器样式及是否启用属于运行中的标签栏，不编码到 Appearance，应由宿主恢复 `indicatorStyle`。

布局以 `.item`、`.content` 或 `.title` 为参考区域；`.title` 水平跟随选中态标题（纯图标／自定义内容按既有规则回退）并限制到 Item 内，垂直跟随 Item，指示器高度始终不超过 Item，供下划线预设使用。布局支持 leading/center/trailing、top/center/bottom、独立宽高、水平/垂直内缩及物理偏移。`width` 统一使用 `.automatic / .fixed(CGFloat)`：自动宽度填充内缩后的参考区域，`height = nil` 也填充该区域；固定尺寸默认可超出参考区域（`.title` 保留上述高度保护）。`limitsSizeToReference = true` 对两种宽度模式及高度均设置参考区域上限；胶囊预设启用，下划线预设不启用。下划线的 `.title` 参考区域本身已限制在 Item 内。宽度模式切换仅改变宽度，不重置参考区域、高度、内缩、偏移、层级或圆角。leading/trailing 跟随 RTL，`offset.x` 始终按物理方向计算。负尺寸归零、非有限尺寸使用参考尺寸、非有限内缩/偏移使用 0；标量限制到 ±1,000,000 pt。`cornerRadius = .automatic` 使用指示器最终宽高较小值的一半，使横向胶囊、圆形和纵向胶囊采用一致的自动圆角规则；`.fixed(value)` 限制到该上限，`.fixed(0)` 为直角。

Demo 的“指示器”菜单提供“固定宽度下划线（20 pt）”及“指示器圆角”选项，可与“长短标题演示”组合体验。

迁移说明：`width` 和 `cornerRadius` 现在使用枚举，原先数值改为 `.fixed(value)`，nil 改为 `.automatic`；下划线工厂的宽度参数 `.content` 改为 `.automatic`，`Reference.content` 保持原义。布局值归档时，宽度和圆角使用可选数值字段。显式 `.underline` 现在与文字等宽；若需要原先 Item 左右内缩 12 pt 的效果，可从 `TabBarIndicatorLayout()` 创建布局，设置 `height = 3`、`verticalAlignment = .bottom`、`horizontalInset = 12` 和 `limitsSizeToReference = true`。`reference` 默认为 `.item`；已有归档保存的显式 Item 几何保持原值。

默认内容区域来自独立布局副本中 UIButton 实际呈现的文字和图片，不含角标；屏幕外标签也可解析。自定义内容通过 `TabBarContent.indicatorContentRect` 提供最终 Cell 局部坐标的区域，nil 或非法值回退到整项。随可用宽度变化的复杂区域可以在下面的几何代理中根据 `itemFrame` 自行计算。

```swift
@MainActor
final class IndicatorGeometry: TabBarIndicatorLayoutDelegate {
    func tabBar(
        _ tabBar: TabBar,
        indicatorFrameFor context: TabBarIndicatorLayoutContext
    ) -> CGRect? {
        CGRect(
            x: context.contentFrame.midX - 16,
            y: context.itemFrame.maxY - 8,
            width: 32,
            height: 6
        )
    }
}

// 宿主通过属性强持有 geometry，标签栏仅弱引用它。
tabs.indicatorStyle = .custom
tabs.indicatorLayoutDelegate = geometry
// 如需自定义绘制，再设置 TabBarIndicatorView 子类。
tabs.indicatorView = customIndicatorView
```

几何代理优先于布局配置；返回 nil 或含负尺寸、非有限值等非法 CGRect 时回退到配置布局，零尺寸可隐藏某项。上下文包括 Item、逻辑索引、标签区域、内容区域、安全视口对应区域、布局方向、traits 和布局配置。所有 frame 使用 Collection View 的滚动内容坐标系，框架负责滚动转换，不要再次减去 contentOffset。回调可能处理屏幕外项，应保持同步、无副作用，不修改标签栏、不依赖调用次数。外部数据变化后调用 `reloadIndicator()`。

自定义视图继承 `TabBarIndicatorView`，在 `update(_:)` 中读取来源/目标索引、连续进度、当前 frame、颜色和圆角；索引为 nil 表示对应端点没有选中项。框架强持有视图并管理 frame、隐藏、层级与交互；业务只布局内部子视图，不修改根视图 frame/transform。替换或设为 nil 会移除旧视图；不能把同一视图交给多个标签栏。代理和视图不进入 Appearance 的复制与归档；布局值和颜色可以复制与安全归档。

指示器是装饰，不参与标签宽度、栏高或点击区域测量；需要预留空间时，在标签内容中提供留白，并用 `PageLayout.tabBarSizing` 的内容下限或独立宿主栏高保证空间。允许超出单项，但始终随内容滚动并裁剪到扣除附件后的标签视口，不能跨到附件、Header 或页面上。前景/背景层都不拦截触摸，也不增加无障碍焦点。

点击、程序化切换和分页共享位置与宽高插值。标签栏的滚动动画独立于指示器是否存在，`.none` 或零尺寸指示器不会关闭标签栏的滚动动画。自定义指示器在程序动画开始时先接收 `progress = 0` 和起始 frame，再按动画进度更新；连续点击从当前 frame 接续，不提前发送目标完成态。取消返回选中项；分页期间修改指示器配置或栏尺寸会保留进度并重新计算端点，程序动画期间修改配置则落到当前选中项，保留已有滚动偏移。每项几何使用该 Item 的 Appearance 或栏级回退；颜色、层级和圆角使用当前已选 Item 的外观，提交选择时更新；Item 外观不会改变标签栏的 `indicatorStyle`。内置图文的默认及显式下划线预设均按各端点的选中态标题（纯图标时为选中态图标）测量，避免分页完成后因字重改变再伸缩一次；此测量不提前改变可见标题或提交选择，取消时恢复原端点。显式 `.content` 布局仍使用当前实际内容区域，自定义内容仍使用其声明的区域。交互分页按手势进度更新，减少动态效果时程序化选择直接完成。

独立“标签外观”和分页“页面”菜单的“指示器”子菜单展示七种效果：默认下划线、固定 20 pt 下划线、胶囊、顶部固定线条、跟随内容宽度、内容背景、自由布局与自定义视图；另提供不使用指示器的隐藏选项，以及自动圆角、直角、固定 1 pt 圆角设置。自定义渐变视图使用框架解析后的 `state.cornerRadius`，与内置指示器遵循相同设置。

默认使用系统材质背景和文字等宽下划线。`.automatic` 在常规垂直尺寸类中上下排列图文，在紧凑垂直尺寸类中左右排列；`.stacked`、`.inline` 可显式指定。纯文字和纯图标项仅布局实际内容。选中指示器支持布局预设、自定义几何，并通过 `.none` 关闭。图标默认保持比例放入 24 pt 区域，可通过 `defaultContentLayout.iconSize` 修改，紧凑高度可使用 `landscapeImagePhone`，支持相应 imageInsets；保留基类的大内容图片属性供自定义呈现使用；默认栏已随 Dynamic Type 增高，不额外启用长按大内容查看手势。普通图片保留 renderingMode；默认 SF Symbol 在缩放后仍按模板着色，显式 `.alwaysOriginal` 保留原色。

内置视觉预设通过 `visualStyle` 独立配置，默认 `.standard` 保持既有外观。它不改变 `contentStyle`、Item、Appearance、标签测量或指示器端点布局：

```swift
pager.tabBar.visualStyle = .fadeAndStretch
// 或仅开启一类效果：.fade / .stretch / .colorTransition / .scale；恢复默认使用 .standard。
var style = TabBarVisualStyle.fadeAndStretch
style.unselectedAlpha = 0.7
style.interpolatesDefaultColors = true // 可与淡化、拉伸组合
style.unselectedScale = 0.94 // 未选中略小，选中恢复原尺寸
pager.tabBar.visualStyle = style
```

| 预设 | 内容呈现 | 指示器中间帧 |
| --- | --- | --- |
| `.standard` | 原样 | 原有线性几何插值 |
| `.fade` | 未选中 alpha 为 0.55，按连续选择程度过渡到 1 | 原有插值 |
| `.stretch` | 原样 | 水平前缘先行、后缘跟进 |
| `.fadeAndStretch` | 连续淡化 | 拉伸跟随 |
| `.colorTransition` | 默认标题与模板图标连续颜色 | 原有插值 |
| `.scale` | 未选中为 0.94 倍，连续恢复到原尺寸 | 原有插值 |

- 淡化适用于内置图文、角标、自定义内容及回退项，作用于框架内容容器，与业务内部 alpha 叠加，不改写业务视图的透明度。禁用项保留自己的禁用外观。`unselectedAlpha` 的有限值归一化到 0.2...1，非有限值回退到 1；选中 alpha 固定为 1。未开启连续颜色时仍遵守既有离散外观契约。
- `interpolatesDefaultColors` 默认 false；开启后，默认内容及自定义模式的回退项按连续选择权重插值标题与模板图标颜色。颜色端点仍遵守标题属性、状态 Appearance 和自动 tint 的既有优先级；动态颜色按当前 traits 解析，在环境或 tint 改变时刷新。使用 extended sRGB 分量插值，精确保留端点；无法转换的颜色保留既有离散配置。原色图片、禁用项、字体、图片切换、阴影及角标仍按离散配置呈现；自定义内容内部颜色由其自身决定。每帧复用基础配置和图标，不请求代理、重新测量或生成图片；UIKit 内部配置更新成本仍需性能采样评估。
- `unselectedScale` 默认 1，有限值归一化到 0.8...1，非有限值回退到 1。开启缩放时框架视觉层包裹图文、角标或自定义内容，独立激活按钮保留完整 Item 点击及无障碍区域；指示器仍使用未缩放的布局几何。自定义内容自己的 transform 不被覆盖，固定高度模式在视觉层内部先按原范围裁切再缩放。禁用项或减少动态效果启用时恢复原尺寸，关闭预设会移除额外视觉层和激活按钮。不会增大布局占位；默认动画不放大，显式弹簧允许下文描述的轻微回弹。
- 拉伸按物理端点判断方向，自动适配 RTL、反向拖动及跨多项跳转；起终点严格采用既有几何，中间可拉长，仍裁剪到标签视口。拉伸本身不引入弹簧越界或第二个计时器；可另设下文的程序选择动画。自定义指示器接收拉伸后的 `state.frame`，`state.progress` 仍是与内容和滚动共用的逻辑动画进度。`.none` 不绘制指示器，淡化动画仍可独立工作。
- 运行中切换不同预设会让程序动画收敛到已选项；交互分页保留进度并重新计算端点，手动滚动偏移保留。归一化值未变化时不刷新。预设不会触发内容代理或尺寸测量，不更改点击、无障碍或分页选择的提交语义。
- 减少动态效果启用时，程序化选择沿用直接完成策略，交互分页不做拉伸形变；降低透明度启用时，不叠加内容淡化。状态读取使用 UIKit 公开的 [Reduce Motion](https://developer.apple.com/documentation/uikit/uiaccessibility/isreducemotionenabled) 与 [Reduce Transparency](https://developer.apple.com/documentation/uikit/uiaccessibility/isreducetransparencyenabled) API。
- Demo 的“标签外观 → 配置 → 视觉与动画”及“页面 → 视觉与动画”可切换全部预设；`--visual-effects` 启动参数用于直接进入淡化与拉伸，`--color-transition` 用于默认图文连续颜色，`--scale-effects` 用于缩放与默认颜色组合。自定义内容无需开启 `tracksSelectionProgress` 即可使用外层淡化；若同时开启，P4C 内部效果与外层效果组合呈现。

程序化选择的运动方式通过 `selectionAnimationStyle` 独立设置，默认 `.standard` 保持原有 0.25 秒平滑插值：

```swift
pager.tabBar.selectionAnimationStyle = .spring
pager.tabBar.visualStyle = .scale // 可选：同时让内容缩放回弹
```

`.spring` 使用同一时钟驱动指示器中心和内容缩放，最多 0.5 秒，末段平滑收敛到零速度；指示器宽高仍按既有有界几何插值，允许与拉伸组合。颜色、透明度、自定义内容的 `selectionProgress`、自定义指示器的 `state.progress` 及标签栏偏移仍在 0.25 秒内有界完成；`state.progress` 不再代表弹簧中心几何的插值比例。默认样式不受影响。内容的装饰性缩放权重限制在 -0.15...1.15：例如 `.scale` 的比例约束为 0.931...1.009；布局和命中区域不变，视觉仍受标签视口裁切。这个内部权重不传给业务内容配置。

连续程序改选保留指示器内容坐标中的中心位置与速度、各项缩放状态与速度；滚动偏移仍采用原有有界插值，不承诺其速度连续。手指分页接管保留当前呈现位置，随后直接跟随分页进度，不保留程序速度或额外松手回弹。交互取消、尺寸／布局变化、重排和减少动态效果通知继续使用现有收敛规则；程序动画中切换动画方式会落到当前选中项，保留手动偏移。没有新增公开完成回调，也不改变选中提交时机。阻尼参数当前固定，未开放质量／刚度或手势速度接口。

Demo 的“视觉与动画 → 选择动画”可切换平滑／弹簧；`--spring-effects` 开启弹簧、内容缩放和连续颜色组合。减少动态效果时程序选择仍直接完成；静止内容尺寸不因弹簧改变。

默认文字和模板图标采用 UITabBar 风格：未选中为 `.secondaryLabel`，选中跟随标签栏的 `tintColor`（包括从父视图继承的颜色），禁用为 `.tertiaryLabel`。显式状态颜色优先；`titleColor`、`iconColor` 设为 nil 时恢复该状态的默认颜色。默认模式下，运行时改变 tint 会立即刷新可见标签，不改变滚动位置和选中动画。深浅色使用动态颜色解析。

默认标签宽度按正常、选中、禁用状态的最大内容尺寸预留，避免选择时字体变化导致跳动。默认 `.content` + `.leading` 使用各项内容宽度与 `minimumItemWidth` 的较大值，靠逻辑起始端排列，不拉伸余量；总需求超出视口则横向滚动。默认最小项宽为 44 pt，默认图文高度仍至少 44 pt；选中项尽量居中，首尾受内容边界限制。布局和字体变化重新对齐，普通刷新保留用户手动滚动位置。RTL 仅反转视觉顺序，逻辑索引不变。

`TabBar.layoutConfiguration.itemSpacing` 控制相邻 Item 布局区域之间的固定水平间距，默认 `0`，适用于默认、自定义和回退内容。它不属于 Item 内部留白，不计入 `minimumItemWidth`，也不替代标签栏两侧 Safe Area；首尾不额外增加间距。负值和非有限值归零，超过 1,000,000 pt 截到该上限。

```swift
tabs.layoutConfiguration.itemSpacing = 16 // 相邻 Item 之间留出 16 pt
tabs.layoutConfiguration.minimumItemWidth = 44 // 单个 Item 的最小布局宽度，不含间距
```

有 n 个 Item 时，总间距为 `max(0, n - 1) × itemSpacing`。先从扣除附件后的标签视口中减去水平内容留白和总间距，再按现有策略分配 Item 宽度；超出视口时，滚动内容宽度为 Item 宽度之和、总间距及水平首尾留白之和。自动内容按扣除间距后实际分配的宽度计算高度；空列表和单项不产生额外间距。间隙不属于任意 Item 的点击区域，也不增加无障碍元素。

运行时修改间距无需重设 Items，保留对象身份、当前选择和选择回调语义。几何变化时，手动偏移限制到新滚动范围，程序动画落到当前选中项，分页交互保持进度并重算端点；归一化后的间距未变化时不触发刷新。居中、边缘渐隐和指示器均跟随最终布局，`.none` 下滚动动画照常工作。Demo 的“页面”及“标签外观 → 配置”中均可通过“标签间距”选择 0、8、16、24 pt。

背景铺满容器，内部 Collection View 和指示器共用扣除左右安全区域及固定附件后的标签视口；附件在各自区域独立接收点击。超出视口的内容在仍有隐藏项的一侧使用 16 pt 渐隐；材质背景不参与渐隐。`tabBarSizing` 显式选择内容最小高度、固定高度或隐藏；变化后容器更新页面边界并保留滚动位置。独立宿主应在布局时使用 `sizeThatFits(_:)`。降低透明度时改用不透明系统背景，减少动态效果时关闭程序化选中动画。角标、选中和禁用状态同步无障碍信息。

分页和非相邻选择继续共享选中标识与居中偏移的连续进度；连续点击从当前位置接续。按住标签按钮后横向拖动时允许 Collection View 接管手势。自定义栏可重写 `setItems(_:)`、`setSelectedItem(_:animated:)` 和 `setTransitionProgress(from:to:progress:)`，调用 super 保持模型同步，使用 `requestSelection(of:)` 发送用户请求。通过 `pager.tabBar = CustomTabBar()` 替换。

迁移旧代码：将 `onSelect` 替换为 `TabBarDelegate`；自定义点击调用 `requestSelection(of:)`；持有并修改 Item 对象，避免复制结构体的假设；读取 title 时处理 nil。Demo 启动页的“标签外观”提供独立标签栏，分页 Demo 的“页面”菜单可切换图文、角标、禁用和指示器样式。首版未提供 scrollEdgeAppearance、More 导航或系统编辑排序。NSCoding 保存 Item 的基类属性、自定义图片、角标与 Appearance；Appearance 的复制和安全归档保留背景、选中标识、布局和状态样式。

例如，旧 `onSelect` 中的业务通知迁移到代理。嵌入分页容器时，代理无需再调用容器切页；内部协调负责完成该操作。

```swift
final class ScreenController: UIViewController, TabBarDelegate {
    let pager = PageViewController()

    override func viewDidLoad() {
        super.viewDidLoad()
        pager.tabBar.delegate = self
    }

    func tabBar(_ tabBar: TabBar, shouldSelect item: TabBarItem) -> Bool {
        true // 业务方可在此否决点击
    }

    func tabBar(_ tabBar: TabBar, didSelect item: TabBarItem) {
        // 此时已提交选择；item 是原始对象，selectedIndex 是当前索引映射。
        print(item.title ?? "", tabBar.selectedIndex as Any)
    }
}
```

### 自定义标签 UI

`TabBar.ContentStyle` 将内容展示分为 `.standard` 和 `.custom`，默认值为 `.standard`。旧版显式使用 `.default` 的调用需改为 `.standard`；枚举原始值保持不变（`standard = 0`、`custom = 1`）。设置 `.custom` 后，由弱引用 `contentDelegate` 为每项提供 `TabBarContent`；切回 `.standard` 恢复内置图文样式，保留 Item 身份和当前选择。内容样式与 `indicatorStyle` 独立，背景、指示器和分页进度仍由标签栏维护。

每项内容以 `UIContentConfiguration` 描述 UI，默认由内容视图的 Auto Layout 自动测量。可以返回系统的 `UIListContentConfiguration`，也可以自行实现配置及 `UIView & UIContentView`，在视图中任意组合编号、图片、标题、副标题或角标。框架继续使用标准 `UICollectionViewCell` 和 `CellRegistration`，业务方无需注册 Cell 或继承 Cell。

```swift
@MainActor
final class TabContentProvider: TabBarContentDelegate {
    func content(
        for item: TabBarContentItem,
        context: TabBarContentContext
    ) -> TabBarContent? {
        let font = UIFont.preferredFont(
            forTextStyle: .headline,
            compatibleWith: context.state.traitCollection
        )
        var configuration = UIListContentConfiguration.cell()
        configuration.text = item.title
        configuration.textProperties.font = font
        configuration.textProperties.color = context.state.isDisabled ? .tertiaryLabel
            : (context.state.isSelected ? context.tintColor : .label)
        configuration.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: 12, leading: 16, bottom: 12, trailing: 16
        )
        // 不需要计算文字宽高；也可以返回自己实现的 UIView & UIContentView 配置。
        return TabBarContent(configuration: configuration)
    }
}

// 在控制器中强引用 provider；contentDelegate 本身为弱引用。
let contentProvider = TabContentProvider()
pager.tabBar.contentDelegate = contentProvider
pager.tabBar.contentStyle = .custom
// 业务自有数据发生变化时：
pager.tabBar.reloadContent()
```

配置与测量遵循以下约定：

- `context` 提供当前 `UICellConfigurationState`、tintColor、视觉方向、扣除左右安全区域、固定附件和水平内容留白后的可用宽度，以及当前生效 Appearance 的独立副本。尚未布局时宽度可能为 0。业务决定如何使用 Item 和 Appearance；框架不会把默认样式强加给自定义内容。
- `TabBarContent(configuration:)` 默认自动测量，`size == nil`。框架用独立的内容视图调用 `systemLayoutSizeFitting`：先以压缩目标求首选宽度，再由普通 Auto Layout 测量宿主以水平优先级 999 尝试视口内的首选宽度（未知视口或 `.content`／`.fixed` 时使用内容首选宽度）；业务 required 最小宽度可以影响首选宽度，但不会改变 `.equal` 的最终项宽。然后由布局应用 `minimumItemWidth` 和 `layoutConfiguration.itemSizing` 分配宽度，以水平 `.required`、垂直 `.fittingSizeLevel` 定宽求高度；限制内容宽度的策略（`.equal`、`.fixed`、设上限的 `.content`）的水平测量优先级为 999，以避免与业务 required 最小宽度冲突，Cell 仍严格使用分配宽度。内容策略下，建议高度取各项所需高度的最大值，再由容器应用最低栏高；固定策略裁切，`.hidden` 隐藏标签栏。所有 Cell 使用扣除外围上下留白后的实际栏高。
- 自定义视图需要完整的内部 Auto Layout 约束或能参与求解的 `intrinsicContentSize`。例如多行 UILabel 应连接内容视图四边，框架不额外添加业务内边距。`targetSize` 本身不是最大尺寸；普通 UIView 只重写 `sizeThatFits` 也不代表它一定参与 Auto Layout 测量。手动布局视图可继续提供显式尺寸，或自行实现 `systemLayoutSizeFitting`。
- 仍可使用 `TabBarContent(configuration: configuration, size: CGSize(width: 160, height: 76))` 跳过自动测量；它是理想尺寸覆盖，最终宽度由 `layoutConfiguration.itemSizing` 决定，可扩展，也可在 `.equal` 下小于理想宽度。`size` 现在为 `CGSize?`，旧的显式尺寸初始化调用保持可用，读取属性的代码需要处理 nil；赋值 nil 可恢复自动测量。显式尺寸和自动测量结果必须为有限正数且不超过 1,000,000 pt，否则该项回退到默认内容；理想尺寸不再混入 Cell 最小宽度，高度不额外设下限（自动测量尺寸向上取整到 pt）。显式尺寸不限制到视口；自动测量可能压缩可换行内容。
- `PageLayout.tabBarSizing` 默认 `.content(minimum: 44)`。内容高度 28 pt 时，下限 32 / 60 / 44 分别得到实际高度 32 / 60 / 44；内容需要 80 pt 时，这三个下限均得到 80。`.fixed(32)` 始终使用 32，`.hidden` 隐藏。内置图文与回退项另遵守 `defaultContentLayout.minimumHeight`；宽度统一由 `layoutConfiguration` 控制。
- `TabBar.layoutConfiguration.minimumItemWidth` 默认 44 pt，同时作用于默认、自定义及回退项。0 表示不额外设下限，负数归零，非有限值恢复为 44，超过 1,000,000 pt 截到该上限。它是 Cell 最小布局宽度，不改变业务返回的理想尺寸，也不扩大 Cell 外的命中区域。较小的宽度或栏高属于业务主动选择的紧凑交互，不能据此认为仍有 44 × 44 pt 点击区域。
- `.balanced` 的宽度分配连续：320 pt 视口中，理想宽度 `[160, 44]` 得到 `[160, 160]`，变成 `[161, 44]` 后得到 `[161, 159]`，不会再跳到 `[218.5, 101.5]`。这是对原“固有宽度加平均剩余空间”策略的行为调整。减少最小宽度不会关闭剩余空间分配，两个短标签仍可能等宽填满整栏。
- 内容根视图须适应实际分配宽度，包括 `.equal` 下的压缩。`.balanced` 和未设上限的 `.content` 允许内部 required 最小宽度撑开单项并横向滚动；`.equal` 不会因此增宽，业务需自行降级内容或约束。根视图的 required 固定宽度、自身矛盾的 required 约束不受支持。有限正数检查不负责诊断业务约束冲突。自动内容在实际分配宽度下重新测高，业务自定义内边距由内容视图负责。
- 未设置代理、代理释放后下一次标签栏布局、返回 nil 或尺寸无效时，对应项回退到默认内容。允许同一栏混用默认项和自定义项。
- **P4B 接口迁移：** 内容代理改为 `content(for:context:)`，不再接收可变 `TabBar` 或 `TabBarItem`。`TabBarContentItem` 是单项只读快照，`identifier` 对应原 Item 的对象身份但不持有它；原对象释放后不能将该身份当作持久业务标识。逻辑索引、总项数、布局配置和默认内容布局通过 `context.index`、`itemCount`、`layoutConfiguration`、`defaultContentLayout` 读取。外观 getter 返回独立副本。旧协议方法需要迁移，没有兼容别名。
- 配置应只依赖单项快照、显式上下文和当前外部数据。不要捕获标签栏读取其他项或用回调次数驱动业务。外部数据及跨项依赖变化统一调用 `reloadContent()`，框架不要求业务版本号或依赖列表。配置应独立描述完整内容；不要返回随后原地修改、却不通知框架的共享配置。
- 框架按 Item 身份复用配置与自动测量结果。单项属性变化只失效该项；选择变化在整栏外观不变时复用其他项。外观、布局、tint、traits、模式和显式重载等环境变化会刷新相应缓存；选中项外观变化（包括移除外观）影响整栏。Item 的 `tag` 变化现在也自动通知宿主。重排后使用新索引请求受影响项，删除项淘汰缓存，代理变化重新解析，nil／非法尺寸的回退结果也会缓存。
- 逐项缓存最多保留最近两个输入组合，另保留既有已应用与候选测量快照；不会无限积累宽度或缓存测量视图。自动内容只有配置输入和最终分配宽度都未变时才复用高度；邻项改变宽度分配时仍重新测高。候选宽度探测可以触发配置请求，但不能改变当前显示。
- 提供方法应同步、无副作用，不得在其中修改标签栏或 Item、触发布局或重载。自动测量由框架构造独立视图；不要在代理回调中自行构造或缓存正在显示的视图。状态样式宜保持约束尺寸稳定，或为显式尺寸取各状态最大值。
- `reloadContent()` 不发送选择回调。内容及指示器端点几何不变时保留手动滚动偏移、正在进行的选择动画和分页进度；几何变化时将手动偏移限制到新的可滚动范围，选择动画落到已选项，分页则按相同逻辑进度在新布局中重新定位。`.standard` 下调用此方法或设置 `contentDelegate` 不改变当前显示和交互。弱引用释放不会主动触发布局，需要立即回退时可显式清空代理或请求标签栏布局。
- `sizeThatFits(_:)` 只测量建议宽度对应的高度，不提交配置、不改变当前 Cell 布局、偏移或指示器。实际布局时才采用实际视口的配置与尺寸。显示快照与最近一次候选测量分开缓存，重复询问相同宽度不会反复调用代理或构造测量视图；候选宽度变化仍可能触发代理，所以回调不能假定标签栏已经改变 frame。
- 测量视图处于隐藏、无交互和无障碍入口的独立宿主中，继承标签栏 traits、tint 和视觉方向，完成测量后移除；不会借用正在显示的 Cell。`makeContentView()` 和配置更新可能用于测量，不能依赖可见性或触发业务副作用。配置需独立描述完整内容。业务异步数据变化后调用 `reloadContent()`；仅在某个显示视图上调用 `invalidateIntrinsicContentSize()` 不会自动清除标签栏缓存。
- 自定义配置的 `updated(for:)` 接收 `UICellConfigurationState`，其中包含视觉选中预览、禁用和真实按压高亮。点击立即预览目标项，分页过半预览目标项，回退或取消时恢复；提供方法的 `context.state.isSelected` 仍表示已提交的逻辑选择，状态外观应在 `updated(for:)` 中处理。高亮变化仅更新内容配置，不重新询问尺寸。提供方法的 `context.state` 高亮为 false；框架只保证 traits、选中、禁用和运行时按压高亮，不承诺同步 Cell 的焦点、编辑或多选状态。`UIContentView.configuration` 应覆盖旧状态并复用子视图。默认、自定义及回退模式共用同一个框架内容容器和激活按钮；切换模式不会重建整个 Cell 内容容器。兼容的业务配置通过 `configuration` 原位更新；业务配置不兼容时仅替换内部自定义视图。iOS 16+ 使用 `supports(_:)` 判断业务配置兼容性，iOS 15 按配置类型判断。离开自定义模式会释放业务视图，恢复时按当前配置重新创建，不隐藏缓存旧内容。
- **P4C 连续呈现（显式开启）：** 设置 `TabBarContent.tracksSelectionProgress = true` 后，可见内容的 `updated(for:)` 通过 `UICellConfigurationState.selectionProgress` 接收 0...1 的连续选择程度；默认 false，旧配置保持离散更新。进度与指示器、内容偏移使用同一动画时钟，不重新请求代理或测量尺寸，相同进度不重复更新。`isSelected` 仍保留点击预览／分页过半切换语义，无障碍选中仍以逻辑提交为准。
- 连续进度只驱动呈现，不应修改固有尺寸或约束。测量上下文中的进度按已提交选择返回 0 或 1；不要按它改变测量结果。跨多个标签直接插值起终项；连续改选从各项当前程度接续，短时间内可能有多个部分选中项。分页取消时随反向进度恢复，提交／无动画选择收敛到目标；重排清除旧索引的进度。尺寸或内容几何改变沿用现有规则：程序动画收敛，分页重算端点并保留逻辑进度。
- 开启连续内容后，即使 `.none` 指示器和无滚动距离，也能执行内容选择动画。减少动态效果时程序选择直接完成；交互分页仍按实际手势进度呈现。业务如增加缩放等运动效果，应自行遵守减少动态效果设置，不额外叠加 UIView 动画或创建计时器。Demo 的自定义卡片展示连续描边宽度与编号背景透明度；默认图文、标题字体及颜色仍使用既有离散外观。

自定义配置可按以下方式读取进度；提供方法只需将返回内容的 `tracksSelectionProgress` 设为 `true`：

```swift
func updated(for state: UIConfigurationState) -> Self {
    guard let state = state as? UICellConfigurationState else { return self }
    var result = self
    result.selectionProgress = state.selectionProgress
    result.isHighlighted = state.isHighlighted
    return result
}
// 在 UIContentView 中应用到颜色、透明度或图层等，不改变测量几何：
// layer.borderWidth = 1.5 * configuration.selectionProgress
```

- 每个标签保留一个由框架管理的整项点击和无障碍入口。自定义视图内部控件不参与命中测试或独立无障碍导航；如需标签内的独立按钮，当前接口不提供该交互模型。点击否决、禁用、程序化选择和分页手势的回调语义均沿用原规则。
- `TabBarContent.accessibilityLabel`、`accessibilityHint`、`accessibilityValue` 可覆盖描述；nil 沿用 Item 标题／描述与角标值。选中和禁用 traits 由框架维护，避免重复暴露内部标签。

完整自定义视图示例见 [CustomTabContent.swift](Examples/StickyPagerDemo/StickyPagerDemo/CustomTabContent.swift)：编号、标题、副标题组成卡片，演示按压、选中、禁用、Dynamic Type 与 RTL。Demo 首页“标签外观”→“配置”→“自定义卡片”，或分页 Demo“页面”→“切换自定义标签”即可查看；`--open-demo --custom-tabs` 可直接启动。Demo 的卡片内部使用 Auto Layout 和 UILabel 固有尺寸，不再手算文字宽高。“页面”→“切换多行副标题”使用包含换行的两段文字，确保宽屏也能演示多行测量、栏高增长与恢复；“刷新自定义内容”演示同尺寸更新后保持手动滚动位置。“切换紧凑标签”使用仅含 UILabel 的 `UIContentView`，通过字体固有尺寸和内边距约束自动测量；“标签栏高度”菜单可选择最小 32／60／44、固定 32／60 或隐藏，演示紧凑内容低于 44 和隐藏后恢复。其中最小栏高随大字号内容增高。Demo 的固定栏高不足以容纳卡片时，自动收起编号和副标题，显示带选中边框的单行紧凑卡片；标题字号按扣除 `layoutConfiguration.contentInsets.top/bottom` 后的 Item 可用高度适配；在固定栏高下切换无留白、对称或非对称留白也会重新适配。切回最小栏高后恢复完整卡片，并将外围留白计入栏高。其他业务自定义内容仍遵守框架的裁切契约。“页面”→“标签宽度”提供紧凑编号内容、24／44／120 最小项宽，以及首项内部 required 最小宽度为 `max(480, availableWidth + 80)` pt 的示例；后者在 `.balanced` 和未设置宽度上限的 `.content` 下可超出视口并横向滚动，不适用于要求内容可压缩的 `.equal`。最小项宽是下限，显式 `.balanced` 策略下内容较少时余量仍会均分。

容器中设置最小栏高，无需业务计算内容高度：

```swift
pager.tabBar.contentDelegate = provider
pager.tabBar.contentStyle = .custom
pager.layout.tabBarSizing = .content(minimum: 32) // 内容较小时栏高为 32，需要更多空间时自动增高
pager.tabBar.layoutConfiguration.minimumItemWidth = 24 // 按需选择紧凑项宽；默认仍为 44
pager.tabBar.layoutConfiguration.itemSpacing = 8 // 相邻 Item 间距；默认 0
// pager.layout.tabBarSizing = .hidden // 恢复为 .content(minimum: 44) 即恢复默认下限
```

独立标签栏应在布局中使用 `sizeThatFits(view.bounds.size)` 取得当前宽度对应的内容高度，并由宿主设置最终高度。独立使用不读取 `PageLayout`；需要最小 44 pt 时，宿主使用 `max(44, measuredHeight)`。

### 滚动坐标与布局

令顶部安全区域高度为 `S`，Header 折叠范围 `C = max(0, headerHeight - S - minimumHeaderHeight)`，当前页归一化位移 `q = contentOffset.y + adjustedContentInset.top`。实际 Header 总高度至少为 `S + minimumHeaderHeight`，保证短 Header 的标签栏也不会进入系统栏区域；无 Header 时标签栏直接位于 `S`：

- `Header 折叠量 = clamp(q, 0...C)`。
- `内容位移 = max(0, q - C)`。
- 向上先消耗 Header 距离，再滚动内容；向下先回到内容顶部，再展开 Header。
- 采用 `.container` 时，顶部越界让容器整体向下平移。选择 `.page` 时，负位移由列表原生回弹呈现。

所有内容页的根视图顶部始终与当前 `TabBar` 顶部对齐，底边固定在容器底边；标签栏显示在页面上方，并优先接收重叠区域内的触摸。令当前 Header 折叠量为 `c`、标签栏实际高度为 `T`，分页视口从 `S + minimumHeaderHeight` 开始，根视图在其中下移 `C - c`，因此根视图顶部为 `headerHeight - c`。这是真实 frame 布局，不使用 transform 或单独移动滚动内容模拟。

默认情况下，框架为子控制器的 `additionalSafeAreaInsets.top` 叠加 `T`，让使用 Safe Area 的固定控件以及 UIKit 自动调整的滚动内容避让标签栏。主要滚动视图的框架顶部 inset 仍包含折叠量 `c`；若滚动视图与标签栏存在重叠且自动 inset 没有完全避让（例如 `.never`），绑定只补足剩余遮挡高度。位于固定 Label 下方、与标签栏无重叠的滚动视图不额外添加 `T`。更新页面尺寸和 inset 时保留归一化位移 `q`，正文在 Header 折叠期间保持在标签栏下方，完全折叠后再滚动正文。短内容补齐量同时扣除自动及手动避让，保证 UIKit 的实际可滚动范围足以折叠 Header，不修改业务 contentSize。

关闭 `automaticallyAdjustsChildInsets` 后，容器在布局时移除本层标签栏对各已加载子页安全区域、绑定列表内容和指示器的顶部贡献。Header 折叠所需的 inset、业务 inset 和正文位置继续保留。重新开启后按当前栏高恢复避让。

业务修改 `additionalSafeAreaInsets.top` 时应设置业务需要的顶部值，不把 getter 中已包含的标签栏贡献再算入基准；自动避让开启时框架再叠加当前 `T`。只修改其他方向时，框架保留原业务 top，不重复叠加栏高。其他方向的业务 inset 保留，标签栏隐藏／高度变化时更新贡献，页面移除、缓存淘汰或容器释放时恢复最新业务基准。仅替换或解绑主要滚动视图不会移除页面仍需保留的标签栏安全区域。业务在 setter／KVO 同步回调中再次修改安全区域时，框架保留最新业务基准，待嵌套赋值完成后再叠加贡献；框架写入触发的业务回调也遵循此规则。回调中解除安全区域管理后，旧更新不再恢复标签栏贡献。

根视图为普通 `UIView` 且 `UILabel` 与 `UIScrollView` 同级时，Label 可约束到根视图的 `safeAreaLayoutGuide.topAnchor`，滚动视图可约束在 Label 下方；也支持滚动视图铺满根视图。框架不修改业务子视图约束，不需要业务重复添加 Header 高度或监听折叠进度来移动 Label。页面高度随 Header 折叠连续变化，内部布局应响应 bounds 变化；固定 frame 不随父视图变化的子视图仍由业务负责更新。

展开时 Header 从容器 `y = 0` 开始，标签栏紧接 Header；折叠后标签栏位于 `S + minimumHeaderHeight`。旋转、安全区域或 Header 高度配置变化会重新计算 `C`，保留已吸顶状态和页面内容滚动位置；展开状态不因增高而折叠，部分折叠仍保留原折叠距离并限制在新范围内。嵌入其他控制器时，应把容器约束到父视图边界；若约束到父视图安全区域，Header 只能从该容器顶边开始。

Header 内部由禁用用户滚动的 `UIScrollView` 承载，其 `contentOffset` 由共享折叠逻辑驱动，并通过 `setContentScrollView(_:for: .top)` 关联导航栏。iOS 26+ 使用 `topEdgeEffect.style = .soft`，在导航栏后方提供系统渐变模糊效果；Header 的 UIView / UIViewController 接入方式不变。

在导航容器内展示全屏 Header 时，宿主需允许根视图向顶部延伸。iOS 26+ 保留系统导航栏外观即可，避免透明 `UIBarAppearance` 定制干扰原生效果；旧系统可配置当前页面的透明导航外观，并按需求处理 Header 前景内容在导航栏下方的裁剪。Demo 已实现这两条路径，框架不修改业务导航栏外观。

`viewControllerAt` 返回的内容页根视图铺满容器宽度并延伸至容器底边，不扣除左右及底部 Safe Area；容器全屏显示时即与屏幕左右边界和底边对齐，嵌入较窄的父容器时以实际容器宽度为准。Header 展开、折叠及切页时保持这些边界。横向分页步长随容器宽度更新。页面背景可铺满根视图，普通页面的文字和按钮应使用 `safeAreaLayoutGuide` 避让安全区域，滚动内容按 UIKit 的 `adjustedContentInset` 及业务指定的 inset 调整策略避让。框架保留业务配置；默认开启标签栏避让时，框架为使用 `.never` 的主要滚动视图补足标签栏遮挡，但仍需业务自行处理系统安全区域。直接把固定控件约束到根视图 `topAnchor` 会进入标签栏覆盖区域；需要避让的控件应使用 `safeAreaLayoutGuide.topAnchor`。原先按标签栏底部作为根视图起点手写 frame 的页面，应改为依据新的根视图范围与 Safe Area 布局。

分页视口存在侧向安全区时，页面随原生 `UIScrollView` 滚动。分页容器在业务根视图外增加一层普通 `UIView`，按横向偏移补足子页的侧向安全区。对启用了 `insetsLayoutMarginsFromSafeArea` 的根视图，横移期间由这一层传递布局边距，页面停稳或移除时恢复根视图原有的边距继承设置。业务控制器仍是原分页控制器的直接子控制器。手势拖动、减速和点击标签切页时，业务均可使用 `UIView.convert` 取得页面及其子视图的实际位置。

使用 `UICollectionViewFlowLayout` 的网格页还需让 Cell 布局遵循安全区域。Demo 将 `sectionInsetReference` 设为 `.fromSafeArea`，并按同一边界扣除 section 间距和列间距后计算三列宽度；在布局和安全区域变化时更新尺寸。仅保证 Collection View 根视图全宽，或直接用其 `bounds.width` 计算 Cell 宽度，并不能保证 Cell 内容避开横屏安全区域。

框架只持有自己添加的 inset 增量，解绑时移除。业务列表的 `bounces`、`alwaysBounceVertical` 和 `alwaysBounceHorizontal` 由业务配置，框架在绑定、布局与解绑时均不改写。`contentInset` 按方向维护业务基准：外部赋值中数值发生变化的方向按新的业务基准处理，未变化方向保留原基准，随后重新叠加框架贡献。因此可直接设置 `contentInset.bottom = 20`，不会重复计入未修改的 top；原值整组回写也不重复叠加。规则按各分量的新旧数值判断，整组赋值中与当前实际值相同的分量同样保留原基准。getter 返回含框架贡献的实际值，不将 `contentInset.top += 10` 等同方向读改写解释为业务基准增量；这类更新应从业务自行保存的基准计算后赋值。外部 setter 回调中再次更新 inset 时，等待嵌套赋值结束后统一叠加贡献；框架写入 inset 的同步回调中发生的业务赋值也会保留。

解绑只移除框架 inset 贡献，并将折叠坐标还原为业务正文坐标：归一化位移 `q` 转为 `q - clamp(q, 0...C)`。已滚动的正文位置和负向位移保留，部分折叠 Header 的距离不带入业务正文；折叠范围为 0 时不会将负位移归零。目标偏移相同时不额外回写；业务在框架 inset 写入的同步回调中解绑后，旧几何更新不再覆盖已还原的正文坐标。框架不结束业务刷新，也不在解绑时主动纠正越界；inset 与安全区域变化仍由 UIKit 参与布局，此契约不承诺解绑期间屏幕像素完全静止。

解绑也遵循最新业务设置优先：如果在外部 `contentInset`／`verticalScrollIndicatorInsets` setter 的同步回调中退出绑定，先按方向采集尚未完成的业务赋值，再恢复业务基准；已改为业务基准的方向不会重复扣减框架贡献，未修改方向也不会保留旧贡献。恢复 content inset 的回调中更新指示器 inset 时，后续恢复使用新基准；恢复过程中再次修改 content inset 或指示器 inset，保留最终业务值，包括恢复 setter 的 KVO `.prior` 前置通知中的赋值；框架旧恢复参数不覆盖嵌套业务设置。显式解绑与释放绑定时的自动解绑采用同一规则。

分页临时隐藏的解绑恢复会保留回调中新设置的纵向／横向显隐，包括跨轴同值赋值；收尾观察只存在于恢复期间，结束后不再处理业务属性。显式选择 `.preserve` 时仍不写入显隐。这项保护仅适用于 inset 与指示器显隐，不改变上述正文坐标换算，也不把同步回调中的 `contentOffset` 改动判断为业务主动定位；事务内主动定位、后台页位置记录和其他交互开关继续沿用原契约。

短／空内容只有在 Header 折叠范围大于 0 时才添加底部补齐 inset，以保证 Header 能完整折叠。折叠范围为 0（包括没有 Header）时，框架不补齐底部空白，保留业务底部 inset；顶部标签栏避让、系统安全区域与内容位置协调仍正常工作。运行时移除或恢复折叠范围，会相应移除或恢复这部分底部贡献。

纵向滚动指示器避让标签栏覆盖区域，不重复添加 Header 避让距离。自动发现和显式绑定共用同一套规则。

双层分页中的每一层都按自身的可见范围挂载嵌套页面，由 UIKit 布局内层列表的滚动指示器。滑到底时，停靠位置以同一窗口、相同可见范围的原生滚动视图为参照，滑块底端可以位于安全区底边上方。

- 开启 `automaticallyAdjustsScrollIndicatorInsets`（默认）时，由 UIKit 避让安全区。若列表的左、右或底边有安全区，且对应的业务指示器边距为 0，框架会在该边预留一个物理像素，让 UIKit 将安全区计入轨道。屏幕旋转或系统栏变化后按列表当前的安全区重新计算。已有的非零边距沿用业务值。
- 关闭自动调整时，绑定只补足顶部的标签栏遮挡，侧边和底边距由业务控制。

`verticalScrollIndicatorInsets` 按方向记录业务基准。修改 bottom／left／right 不会重复计入其他方向的框架贡献，同方向读改写的限制与 `contentInset` 相同。解绑恢复最新业务边距。绑定保留业务的自动调整开关和横向指示器 inset。隐藏的纵向指示器在恢复显示时重新计算边距。

`PageViewController.hidesChildScrollIndicatorsDuringPaging` 默认是 `true`。横向分页拖动、减速和切页转场期间，容器会临时隐藏子页主要滚动视图的横向和纵向指示器。此行为也适用于缓存页，以及分页途中加载或重新绑定的列表。长列表、短列表和空列表遵循相同规则。

```swift
// 由业务自行管理列表指示器的显隐。
pager.hidesChildScrollIndicatorsDuringPaging = false
```

分页结束、取消、列表解绑或在分页中将此属性设为 `false` 时，容器恢复业务最近设置的 `showsVerticalScrollIndicator` 和 `showsHorizontalScrollIndicator`。临时隐藏期间读取这两个属性均得到 `false`，业务在此期间的赋值（包括再次赋值 `false` 和显隐回调中的嵌套赋值）都会用于恢复。关闭自动隐藏后，列表指示器的显隐由业务和 UIKit 管理。指示器边距的处理独立于此开关。

显式选择 `.page` 策略时，列表原生拖动保留 UIKit 的减速和回弹。Header / 标签栏纵向拖动由框架 pan 识别器驱动同一坐标，Header 完全折叠后可继续滚动正文；拖动与 display link 惯性均限制在合法滚动范围内，到达边界即停止，不模拟列表越界或弹簧回弹；同一次拖动到达边界后立即反向移动即可响应，不需要先抵消越界距离。Header 内按钮、输入控件和独立手势区域优先处理自身操作。

Header／标签栏开始纵向拖动或横向分页开始时，仅在业务列表 `isDecelerating == true` 时发送停止原生减速的定位请求。同一次分页的开始、候选页建立与候选页变化共用一次交接，不重复停止；每次新的分页拖动仍会取消框架自身的旧拖动和惯性。静止列表与业务程序化滚动动画不额外发送停止请求。后续用户拖动正文、必要布局及切页位置恢复仍可写入坐标，不保证业务动画跨这些位置协调继续运行。

这里的业务滚动开关指 `viewControllerAt` 返回的内容页内部主要 `UITableView`／`UICollectionView`／`UIScrollView` 的 `isScrollEnabled`，不是数据源方法，也不同于容器控制横向切页的 `isPagingEnabled`。

已绑定的业务列表设置 `isScrollEnabled = false` 后，Header／标签栏暂停整次纵向联动，不再通过这些手势折叠／展开 Header 或推进正文。关闭开关时立即终止正在进行的框架拖动和惯性；重新启用后由新手势恢复，旧拖动和旧惯性不会续接，包括业务滚动视图在框架开始拖动的同步定位回调中关闭后立即重新开启的情况。框架不修改业务开关，也不把它作为坐标冻结：必要的布局、切页位置恢复和业务程序化位置更新继续协调。没有绑定滚动视图的普通页面保留原有 Header 交互。若列表在自动发现之前就已禁用，现有自动发现规则仍会跳过它；需要布局与位置协调时，通过 `setScrollView(_:forPageAt:)` 显式绑定。

一次 Header 拖动只由开始该次交互的识别器驱动，其他识别器不能改写位置或提前结束交互。替换标签栏、切页、重新绑定或布局变化会使旧拖动失效，后续新拖动可以重新开始。

### 页面切换与更新

- 页面首次绑定主要滚动视图且没有历史位置时，在叠加框架滚动 inset 前，以 `max(0, contentOffset.y + adjustedContentInset.top)` 作为业务正文位置基准，不再默认从正文顶部开始。负向回弹不存为历史正文位置；最终显示仍受共享 Header 对齐和合法滚动范围约束。Header 部分展开时暂时对齐共享折叠量，初始正文位置留待后续吸顶切回时恢复。已有历史记录（包括位置 0）时，继续按页面标识恢复，替换滚动视图、重新发现及缓存重建不以新列表的初始 offset 覆盖历史。
- 切页保留共享 Header 折叠量。完全折叠时恢复目标页内容位置；部分展开时目标页对齐共享 Header，不显示与 Header 冲突的历史深层内容。
- 开始切页时只交接旧页正在进行的原生减速，同一次分页不重复停止；旧页观察回调不能改变当前 Header。原生 pan 的 `.cancelled` 始终恢复原页与正文位置，即便已越过半页也不发送 `didSelectPageAt`；正常松手仍由 UIKit 的位置与速度决定吸附，直到分页确定后才提交选择。
- 重排保留选中标识。删除当前页时选择原索引的新页面，越界则选择最后一页；零页面清空选中状态。
- 重复标识拒绝整次 reload，并打印调试诊断；旧快照保持不变。
- 缓存淘汰解除观察并释放控制器，保留轻量内容位置。再次访问向数据源重新请求控制器。
- 内容位置由当前页滚动记录；后台页因 Header 布局而临时对齐、重新绑定或被淘汰时，不以临时偏移覆盖该记录。父控制器出现或消失期间淘汰页面，先完成该页未结束的 appearance 回调，再解除父子关系。
- 相同标识的 reload 不重新创建控制器；业务内容刷新由页面控制器负责。删除标识会清除对应状态。
- 同步回调允许发起新的切页或重载。成功接受的新快照取消尚未提交的旧选择；被拒绝的重复标识／重复标签快照不取消原转场。页面加载、挂载和绑定返回后按稳定标识核对记录，旧索引不会继续用于新快照。
- 子页面 appearance 配对期间发起的选择或合法重载先登记，在当前配对结束的安全点处理，并在最外层调用返回前完成同步处理，不另排一轮 RunLoop。连续待处理选择以最新有效请求为准；重载使此前未提交的选择失效。回调内不能以刚发出的请求推定 `selectedIndex` 已立即改变。已经提交的选择仍按顺序通知一次；被替代且尚未提交的请求不通知成功选择。
- Header／标签栏拖动及惯性的 offset 写入允许业务同步切页、解绑或替换列表。回调返回后旧交互停止消费位置，不将旧列表的正文位置写入新页面历史。
- Header 高度变化保留并钳制折叠距离；仍完全折叠时保留内容位移。尺寸变化取消未完成转场并对齐已选页面；有效范围内保留内容位置，视口放大导致可滚动范围缩短时，将当前位置和保存位置钳制到新的底部边界。尺寸转场完成时，先恢复保存位置、完成页面布局，再按最终可滚动范围限制保存位置并再次对齐，最后恢复滚动记录，避免该收尾布局内的 offset 回写覆盖正文位置。若收尾阶段的延迟行高结算使底部边界缩短，后续窗口缩小或切页仍从结算后的正文位置恢复，不重新恢复已越界的旧位置。该收尾同时适用于当前页和已加载的缓存页，不改变业务行高估算配置；LTR／RTL 遵循相同正文位置契约。

子页面布局重入容器时，内层退出恢复进入时的布局保护标记，避免中间 offset 回写改变外层正在维护的 Header 折叠量和保存位置。

正文位置保护仅作用于框架拥有的尺寸布局事务：开始时保存位置，完成时同步完成页面布局、限制合法范围并对齐；完成回调收尾后立即交还原生滚动所有权，不保留空闲期可见行几何基准。新尺寸转场会使旧 completion 失效；重载、页面移除或绑定失效后也不保留可用于空闲期回滚的行几何基准。`UITableView` 同行数高度更新、`performBatchUpdates`、`scrollToRow` 和 `setContentOffset` 无需额外接入，按原生行为执行并记录新位置。即使行坐标、内容高度与 offset 同步变化，也不能据此判断来源并回滚业务定位；框架不关闭行高估算、不特判 10.5 pt。事务外的原生估算补偿仍可能改变绝对 offset，当前 iPad 原生分屏回归仍有 10.5 pt 偏移待定位；不能用事务内受控测试通过代表该问题已解决。原始失败与各类验证分别记录，见 [验证记录](Validation/README.md)。

Demo 的 Header 进度由独立状态保存，不通过无障碍诊断 getter 反向读取；保留字号与系统容器变化时的原有测量刷新。UI 回归通过标识与短状态 label 的条件查询等待页面／方向，保持原 5／6 秒预算，不在 `XCTWaiter` 谓词内同步拉取完整快照。手势诊断仍可单独读取，包含纵向原生松手速度与目标位置；50 pt 短拖动分别验证正常输入和主线程停顿下的 LTR／RTL 行为。分屏额外覆盖历史 582 pt 位置，以及途中读取／不读取列表的两条路径，避免把观测影响误判成修复。偶发偏移和吸顶是否收敛，以各条真实用例和失败调用链分别判定，不能仅凭本轮通过注销历史失败。

横向分页在方向仲裁通过后保留已接受的物理位移：即使主线程短暂停顿使移动事件合并，也不会在 UIKit 开始拖动、重置 translation 时丢失这段位移。LTR／RTL 使用同一物理坐标规则；嵌套横向列表的边界优先级、原生速度与吸附、取消和选中提交回调保持不变。

框架内部的横向分页容器、Header 宿主和标签栏列表均设置 `scrollsToTop = false`，退出点状态栏回顶部。业务列表的 `scrollsToTop` 和 `UIScrollViewDelegate` 保持由业务管理，绑定、切页、布局及解绑不改写该配置；回顶部的触发、代理决定和动画由 UIKit 与业务处理，框架只按实际滚动位置协调 Header。业务页面包含多个列表时，回顶部对象仍由业务配置，不由框架统一开启或关闭。

当前页响应状态栏回顶时，纵向联动只更新当前页。新页面首次加载或异步替换滚动视图并重新绑定时，只更新该页的视口与滚动 inset，其他离屏页保留原来的位置。普通切页和 `reloadData()` 改选缓存页时，容器会在目标页的 `viewWillAppear` 之前同步其纵向布局和正文位置。若请求发生在目标页的滚动 inset 正在写入时，容器会等该次写入完成再处理。期间发起新的切页请求时，以最新的有效选择为准。切回旧页时的显示取决于共享 Header 的状态。

- 没有可折叠的 Header 时，直接恢复该页的正文位置。
- Header 已吸顶时，保持吸顶并恢复该页的正文位置。
- Header 展开或部分折叠时，目标页先对齐当前 Header。若未在该页重新滚动，之后从吸顶状态切回时仍可恢复之前的阅读位置。

### 自动发现和复杂页面

检查根视图并递归遍历子视图，排除隐藏、透明、不可交互、禁用滚动的子树；优先具有纵向滚动证据的候选，其次是短列表及空列表，排除明显只横向滚动的视图。同级候选按可见面积和遍历顺序排序。

复杂页面应显式指定一个主要纵向滚动视图，或明确选择不绑定。框架不同时协调同页多个独立纵向列表，保留业务 `UIScrollViewDelegate` 和原有手势 delegate。

| `ScrollViewBinding` | 行为 |
| --- | --- |
| `.automatic` | 默认值，沿用上述自动发现规则。 |
| `.unbound` | 不发现、不绑定业务列表；重新发现、切页和布局均不自动开启绑定。 |
| `.explicit(scrollView)` | 仅绑定页面视图树中的指定对象。对象移出视图树或释放后，下一次重新发现保持未绑定，不改选其他列表；原对象重新有效后可再次发现并绑定。 |

数据源可在首次绑定前为新控制器提供选择；方法有默认实现，已有接入无需修改：

```swift
func pageViewController(
    _ pageViewController: PageViewController,
    scrollViewBindingFor viewController: UIViewController,
    at index: Int
) -> ScrollViewBinding {
    // 此页面只使用容器布局和分页，内部列表完全独立滚动。
    .unbound
}
```

运行时使用 `setScrollViewBinding(.unbound, forPageAt: index)` 退出绑定，使用 `.explicit(list)` 指定列表；原有 `setScrollView(list, forPageAt: index)` 等价于显式指定，`setScrollView(nil, forPageAt: index)` 仍恢复自动发现。运行时选择优先于数据源，并按稳定页面标识保留，重排、同标识 reload 和缓存淘汰不会丢失；删除标识后清除。未加载页面也先应用选择再绑定，不会先自动接管列表再解绑。运行时传入页面视图树之外的对象会被忽略。

数据源选择在每次创建页面控制器时查询，同标识 reload 复用控制器时不重查。加载及挂载回调中更新的运行时选择优先于外层初始请求；挂载期间重排页面时，查询使用稳定标识对应的当前索引，已移除的页面不再查询或绑定。没有运行时覆盖时，缓存重建会为新控制器查询选择，适合返回新页面自己的显式列表。框架保存显式对象的弱引用；运行时显式选择在缓存重建后若已失效，保持未绑定，需业务重新指定或通过 nil 恢复自动发现。数据源返回不属于页面的显式对象也不会触发自动发现。异步替换显式列表后，应重新 `setScrollView` 指定新对象；只有自动模式才通过 `rediscoverScrollView` 自动寻找替代列表。

明确不绑定或显式对象失效时，框架不为列表创建绑定，不直接叠加滚动 inset、驱动正文或恢复正文位置；退出已有绑定时移除框架贡献并按原解绑坐标契约保留正文位移。页面根视图布局、附加安全区域及横向分页继续生效，因此 UIKit 仍可能因布局变化调整列表几何。从 Header／标签栏起拖时，展开后的顶部越界遵循当前页的回弹策略；正文区域不启用框架的普通页面兜底拖动，业务列表仍可独立滚动。重新绑定时沿用已有页面位置历史；无历史时采用业务当前正文位置。

自动模式下没有发现滚动视图的普通页面继续保留共享 Header 状态，并支持在内容区、Header 和标签栏上下拖动以折叠或展开 Header，不额外包装滚动容器。这类普通页采用默认 `.automatic` 时，Header 完全展开后继续下拉会带动容器整体回弹。选择 `.page` 时，普通页面的纵向位移限于 Header 折叠范围，惯性在边界停止。内容区的按钮、输入控件和独立手势区域优先处理自身操作。异步创建滚动视图并重新发现后，自动恢复由列表驱动的联动。

### 双层分页共用外层 Header

在外层数据源的 `pageViewController(_:viewControllerAt:)` 直接返回另一个 `PageViewController`。外层设置 Header，内层配置自己的标签和页面，让 `headerView`、`headerViewController` 保持为 `nil`。外层对这一页使用默认的 `.automatic`。复杂内页需要显式选择主要列表时，在**内层**设置绑定；外层会忽略跨层的显式列表请求。两层分别配置数据源，各自维护选中索引。

- 向上拖动内页列表时，先折叠外层 Header，超过折叠范围的位移继续滚动正文。向下拖动时先返回正文顶部，再展开 Header。两排标签依次停在 Header 下方。
- 切换内层标签保留外层折叠进度，每个内页按稳定标识保存正文位置。短列表和空列表同样可以把 Header 推到吸顶位置。整个内层容器因缓存上限被重建时，仍按两层页面标识恢复选中内页和阅读位置。
- 如果业务保留了内层控制器，外层移除该页或释放后，内层可以独立滚动和切页。再次嵌入同一实例时保留它最新的选中页和阅读位置，已缓存的页面随新的父子关系调整布局。
- 从外层 Header 或标签栏开始纵向拖动时，若外层调用 `reloadData()`，本次拖动及其惯性结束。下一次拖动从当前折叠位置开始。
- 从内页正文横滑时，内层在该方向有相邻页就优先翻页。到达内层首尾后，下一次向外拖动可切换外层页面。左右方向随 RTL 布局改变。
- 下拉越过顶部时使用当前内页的回弹策略。`.container` 带动外层 Header、两排标签和正文一起回弹，带原生下拉刷新的列表可使用 `.page`。
- 在外层为这页指定 `.unbound` 可让内层独立滚动。本文覆盖一个可折叠 Header 与两级分页；两层各自配置可折叠 Header 的连续交接不在此范围内。

Demo 首页的「双层分页演示」提供长、短、空列表和相邻外页。完整接入见 [NestedDemoPager.swift](Examples/StickyPagerDemo/StickyPagerDemo/NestedDemoPager.swift)。

### 顶部下拉回弹

`PageViewController.topBounceBehavior` 控制顶部越界由谁呈现，默认值为 `.automatic`。`.container` 让 Header、标签栏和页面一起向下平移，Header 高度不变；顶部露出容器背景，导航栏及系统 Tab Bar 不随之移动。正常布局、折叠进度和页面历史不保存临时回弹距离。

```swift
// 某页运行时改用列表回弹；页面标识必须属于当前有效快照。
pager.setTopBounceBehavior(.page, forPageIdentifier: "comments")

// 清除运行时覆盖，重新使用 DataSource 配置或容器默认值。
pager.setTopBounceBehavior(nil, forPageIdentifier: "comments")
```

`.automatic` 在本次拖动开始时按当前页决定归属：

| 当前页 | 有 Header | 无 Header |
| --- | --- | --- |
| 已自动发现或显式绑定主要纵向列表 | `.container` | `.page`，标签栏固定，长、短、空列表均遵循自身回弹配置 |
| 自动发现未找到主要列表的普通页 | `.container` | `.container`，从正文可拖动区域或标签栏下拉可观察整体回弹 |
| 显式 `.unbound` 或指定列表失效 | Header／标签栏可整体回弹，正文由业务处理 | 正文由业务处理，标签栏在顶部停止 |

`headerView`、`headerViewController` 及当前内页实际共享的外层 Header 都计入判断。固定高度和已经吸顶的 Header 也算有 Header；单独设置 `layout.headerHeight` 不算。异步列表重新绑定后，下一次拖动使用新的绑定状态。升级前依赖无 Header 列表和标签栏一起下移的页面，可显式指定 `.container` 保留原手感。

DataSource 可按页面覆盖默认策略；默认实现返回 nil：

```swift
func pageViewController(
    _ pageViewController: PageViewController,
    topBounceBehaviorForPageAt index: Int
) -> TopBounceBehavior? {
    pageIDs[index] == "comments" ? .page : nil
}
```

优先级为运行时页面覆盖、DataSource 页面配置、容器默认配置。返回 nil 继承下一层配置；显式返回 `.automatic` 则按本页判断，即使容器指定了其他模式。DataSource 配置在有效快照重载时查询，不为查询加载控制器。运行时覆盖按稳定标识保留，重排及缓存重建不丢失；删除标识时清理，未知标识请求忽略。拖动期间修改策略不改变该次手势的归属，回位完成后的新手势使用最新配置。

正文回顶、Header 完全展开后，才进入顶部回弹。`.container` 支持从主要列表、Header／标签栏可拖动区域及自动发现模式下的普通页起拖，短／空内容和无 Header 也可使用。列表的 `bounces = false` 不关闭容器回弹。显式 `.unbound` 或失效的显式绑定不会因此接管业务正文区域；主要列表关闭 `isScrollEnabled` 时继续暂停纵向联动。按钮、输入控件、独立手势、横向分页及系统返回保留交互优先级。

`.page` 将回弹控制权交还业务列表，不强制开启 `bounces` 或 `alwaysBounceVertical`；没有绑定的主要滚动视图时不产生页面回弹。从 Header／标签栏起拖仍在合法滚动范围内停止。两种模式均不改写业务回弹开关或替换业务 delegate；列表底部回弹不由本策略控制。

容器回弹不新增刷新任务或容器级刷新入口，也不承诺通过容器下拉触发页面的 `UIRefreshControl`。需要列表原生下拉刷新的页面选择 `.page`。框架不调用业务刷新控件的 `beginRefreshing()`／`endRefreshing()`；切换策略不会结束已经开始的刷新。

Demo 首页的“顶部回弹演示”和“无 Header 回弹演示”分别提供有、无 Header 的长列表、独立页面刷新、短列表、空列表、普通页及固定控件页面。无 Header 时，可依次在“长列表”和“普通页”下拉，对比标签栏固定和整体移动两种效果。导航栏右侧按钮显示当前容器默认模式（“自动回弹”、“容器回弹”或“页面回弹”），点按可打开单选菜单。选定后，按钮标题与菜单勾选同步更新。“页面刷新”页始终覆盖为 `.page`。

### 下拉刷新

以下约定适用于 `.page` 顶部回弹策略。业务在内容滚动视图上安装 `UIRefreshControl`，监听 `.valueChanged`，管理刷新任务并在完成后调用 `endRefreshing()`。短／空列表若需要原生下拉回弹，由业务自行设置 `alwaysBounceVertical` 等配置；Demo 的列表页显式开启纵向回弹。

先展开 Header，再由列表的原生下拉触发刷新。框架不读取刷新状态，不因刷新而强制展开 Header、重置正文位置或禁止 Header / 标签栏拖动；刷新期间仍按实际滚动位置协调，向上滚动可正常折叠 Header。Header / 标签栏拖动仅在合法范围内协调，不制造下拉越界，也不手动触发刷新。

UIKit 收回额外顶部 adjusted inset 时，如果 offset 尚未移动、页面已处于正向滚动位置，框架先在同步几何事务中无动画地结算滚动视图已排队的布局，再在原生同步回调退出后的主队列安全点保留原有归一化位置。这样可避免短列表重载的估算行高稍后结算时，旧 offset 写回又改变 Header 与正文位置。该事务仅覆盖当前已排队的布局，不持续锁定 offset；回调中的新定位、业务 inset、Safe Area、视口变化或解绑优先于旧补偿，等待期间的新滚动也会取消旧请求。已由 UIKit 完成的 offset 补偿不会重复应用；零位置和原生下拉越界继续由 UIKit 回收，不接管业务 delegate、刷新状态或原生减速。

后台页的滚动回调不改变当前 Header；切页到正在刷新的页面时，沿用普通页面的共享 Header 对齐和位置恢复规则，取消切页则保留原页状态。框架不主动开始或结束刷新，也不管理或取消业务请求。

## 测试与证据

主工具链验证命令：

```sh
# 完整库测试含颜色序列采样，使用独立模拟器的 UUID。
SP_SCOPE=library SP_DISABLE_MAIN_THREAD_CHECKER=1 Scripts/validate.sh test
# Demo 单元测试和 UI 测试。
SP_SCOPE=demo Scripts/validate.sh test
# Release 库测试允许 @testable 导入。
SP_SCOPE=library SP_DISABLE_MAIN_THREAD_CHECKER=1 SP_CONFIGURATION=Release Scripts/validate.sh test ENABLE_TESTABILITY=YES
# 指定工具链构建 Demo。
SP_DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer Scripts/validate.sh build
```

`SP_SIMULATOR_ID` 应指向本轮库测试专用的模拟器。在同一设备另行启动 App 会让 `UIKitTestHost` 进入后台，即使测试窗口仍是 key window，动态字体和自动属性更新也可能停在旧值。可在 Xcode 的 Devices and Simulators 中新建同型号、同系统的模拟器，并将它的 UUID 传给验证脚本。

`SP_DISABLE_MAIN_THREAD_CHECKER=1` 仅在生成的库测试宿主配置中移除 Main Thread Checker 注入，供要求无 Checker 的颜色序列采样使用。其他聚焦测试可省略此变量以沿用 scheme 的诊断设置。

`SP_SCOPE=library` 先以根 Swift Package 的 `StickyPagerKit` scheme 执行 `build-for-testing`，再将同次测试包嵌入 `Tests/UIKitTestHost` 的独立最小应用，通过生成的 `Hosted.xctestrun` 执行 `test-without-building`。测试定义及编译仍由 `Package.swift` 管理，宿主不链接 StickyPagerKit，也不包含 Demo 页面；库测试及其宿主均独立于 Demo 工程。`SP_SCOPE=demo`（默认）使用共享 scheme `StickyPagerDemo`，执行 `test` 时运行 `StickyPagerDemoTests` 和 `StickyPagerDemoUITests`，不包含根目录库测试。两种流程都要求显式核对 `SP_DEVELOPER_DIR` 和 `SP_SIMULATOR_ID`，不修改全局 `xcode-select`。

`StickyPagerDemoTests` 是以 `StickyPagerDemo` 应用为宿主的单元测试 target，适合测试 Demo 自身的逻辑、视图控制器和框架接入行为。需要访问 Demo 的内部类型时，可使用 `@testable import StickyPagerDemo`；涉及 UIKit 的测试需在主 actor 上执行。框架自身的回归测试仍放在根目录 `StickyPagerKitTests`，真实点击、拖动和分页手势使用 `StickyPagerDemoUITests`。

`StickyPagerDemoTests` 使用 Swift Testing 覆盖最小接入的数据源与页面独立性、容器安装与布局、切页和导航过程中的 appearance 回调，以及退出导航后的控制器和视图释放。窗口用例在主 actor 上串行运行，挂载到宿主的真实 `UIWindowScene`，结束时恢复原 key window。库测试、Demo 单元测试与 Demo UI 测试的验证范围应分别报告。

```sh
# 仅运行 Demo 单元测试。
SP_SCOPE=demo Scripts/validate.sh test -only-testing:StickyPagerDemoTests
# Release 下使用 @testable import StickyPagerDemo 需要为应用启用可测试性。
SP_SCOPE=demo SP_CONFIGURATION=Release Scripts/validate.sh test ENABLE_TESTABILITY=YES -only-testing:StickyPagerDemoTests
```

UIKit 库测试需要真实 `UIApplication` 生命周期。直接在 Xcode 中对裸 Package 执行 Test，或直接运行 SwiftPM 生成的无宿主 `xctest`，不作为本仓库的 UIKit 验收入口：这种进程没有 application，系统 observation 的提交后清理与场景安全区域不能代表 App。新增环境回归会明确拒绝无宿主运行；导航栏安全区域夹具连接宿主的 `UIWindowScene`；窗口夹具在测试方法的挂载步骤显示（异步 `setUp` 只创建），显示后提交布局并推进运行循环，关闭时在窗口仍可见的阶段移除根控制器、完成消失回调，再隐藏窗口。固定宽度算法用例也连接真实 scene，但由 `TestWindow` 固定窗口尺寸并将屏幕安全区域设为零，仅通过 `additionalSafeAreaInsets` 注入测试条件；系统导航安全区域使用未覆盖安全区域的原生 UIWindow。库依赖 UIKit，不能以 macOS 为目标执行 `swift test`。

`SP_SCOPE=library Scripts/validate.sh build-for-testing` 也会准备宿主和测试包，保存 `Build.xcresult`、`Hosted.xctestrun` 及独立的 `host-build.log`；完整 `test` 另保存 `Result.xcresult`。冻结的宿主／测试包位于忽略的 `Validation/Products/LibraryHosted/<运行名>/`，运行名应唯一。`-only-testing:` 和 `-skip-testing:` 参数继续生效；Release 库测试仍需 `ENABLE_TESTABILITY=YES`。

`TabBarPerformanceTests` 提供默认图文／通用自定义内容与标准／组合效果四组呈现基准。每轮使用 6 个可见项、360×64 pt、LTR 和默认 traits，执行 12 次程序选择，每次手动推进 30 个进度点并同步布局；记录 5 轮，另丢弃首轮预热。窗口和配置初始化、每轮复位不计入测量，选中提交、同步布局及 autoreleasepool 释放计入批次。测量前检查布局后仍存在动画中间态，避免误测静止路径。

```sh
# 先按上文设置实际 SP_DEVELOPER_DIR、SP_SIMULATOR_ID；每次使用新的运行名。
export SP_RUN_NAME="<新的性能运行名>"
SP_SCOPE=library SP_CONFIGURATION=Release Scripts/validate.sh test ENABLE_TESTABILITY=YES \
  -only-testing:StickyPagerKitTests/TabBarPerformanceTests
DEVELOPER_DIR="$SP_DEVELOPER_DIR" xcrun xcresulttool export metrics \
  --path "Validation/Results/$SP_RUN_NAME/Result.xcresult" \
  --output-path "Validation/Results/$SP_RUN_NAME/metrics"
```

基准使用 `XCTClockMetric` 和 `XCTMemoryMetric`，保存整批墙钟耗时、宿主物理内存峰值及内存变化；内存指标不是分配次数或单个标签栏独占内存。当前只建立样本记录，不预设历史回归阈值，不将通过状态视为性能预算达标。比较时需保持设备、工具链、配置和工作量一致，保留全部样本及波动；自定义夹具只代表本测试配置，标准／组合效果的差值也不代表架构优化前后差值。手动进度不经过真实显示节拍，不能据此推导 FPS、GPU 成本、卡顿率或真机表现。指标定义参考 Apple 的[性能测试说明](https://developer.apple.com/documentation/xcode/writing-and-running-performance-tests)和[内存回归测量说明](https://developer.apple.com/documentation/xcode/preventing-memory-use-regressions)。

`TabBarColorPerformanceTests` 在默认图文夹具上提供 P5A 颜色单因素基准，每个路径各有 `First`／`Second` 两项，默认依次关闭／开启连续颜色；其余参数一致。6 个可见项、360×64 pt、LTR、浅色和固定红蓝端点，记录 10 轮并丢弃首轮预热。不同路径的工作量不同，不将批次直接相减分解总成本。

| 路径 | 计时范围 |
| --- | --- |
| `Frames` | 一次标准程序选择的 360 个手动进度点与标签栏同步布局；初始选择提交在计时外 |
| `Commit` | 12 次程序选择及提交布局，连续接管但不手动推进动画 |
| `Complete` | 12 次标准选择，每次推进 30 个进度点并布局 |
| `Combined` | 与完整路径相同，固定开启淡化、拉伸、缩放和弹簧，仅对照颜色开关 |
| `Flushed` | 与逐帧路径相同，逐点再对六个按钮执行 `layoutIfNeeded`，检查实际标题终态颜色 |

所有路径计入测量区间内的 autoreleasepool 释放；按钮同步布局仍不等于完整显示事务或 GPU 呈现。测量期间不启用工作量计数器。`TabBarColorDiagnosticsTests` 另通过内部、按需附加的诊断对象记录基础按钮配置、颜色配置赋值、颜色求值、标题 transformer 创建及框架内容视图布局次数；它们不等于 UIKit 内部布局或堆分配次数。未附加时不创建诊断对象，不影响公开 API。

P5B 在同一默认内容快照内复用已应用的颜色与标题 transformer：无标题或空标题不创建连续颜色 transformer，原色图片不参与连续着色；解析后的颜色结果未变化时不重复赋值按钮配置。标题和图标分别比较；每次必要写入从基础配置生成颜色覆盖，复用未变化通道的 transformer／颜色及原始字体、图片等属性，不缓存上一帧完整按钮配置。标题／模板图标判定和端点相等性在快照建立时计算，四通道插值直接求值，不逐帧创建临时分量数组。快照重新配置时清空复用状态，traits、外观、内容和模式变化仍走既有刷新路径；不量化进度、不扩大公开 API。等色端点仅在支持颜色空间转换时复用，无法转换的颜色继续保留离散配置。

```sh
export SP_RUN_NAME="<新的颜色性能运行名>"
SP_SCOPE=library SP_CONFIGURATION=Release Scripts/validate.sh test ENABLE_TESTABILITY=YES \
  -only-testing:StickyPagerKitTests/TabBarColorPerformanceTests
DEVELOPER_DIR="$SP_DEVELOPER_DIR" python3 Scripts/summarize_validation.py "Validation/Results/$SP_RUN_NAME"
DEVELOPER_DIR="$SP_DEVELOPER_DIR" xcrun xcresulttool export metrics \
  --path "Validation/Results/$SP_RUN_NAME/Result.xcresult" \
  --output-path "Validation/Results/$SP_RUN_NAME/metrics"
printf '%s\n' '{"reversed":false,"profiling":false}' > "Validation/Results/$SP_RUN_NAME/sampling-contract.json"
python3 Scripts/summarize_color_performance.py "Validation/Results/$SP_RUN_NAME"
```

反向轮使用同一冻结测试包、单独结果目录和复制的 `Hosted.xctestrun`，在 `TestConfigurations[].TestTargets[].EnvironmentVariables` 中设置 `SP_TAB_COLOR_REVERSE=1`，并在采样契约中写入 `reversed:true`；此时 First 开启颜色、Second 关闭。保留构建时的源码指纹，执行前确认当前源码仍匹配，串行使用 `xcodebuild test-without-building -parallel-testing-enabled NO`。不要仅在命令行设置普通环境变量后假定它已传入测试宿主。汇总脚本按契约映射实际颜色开关，保留原始 CSV 与全部样本，兼容部分 xcresulttool 清单重复 `.csv` 后缀；缺少对照、重复环境、非有限值或非 10 样本均报错，不静默合并。

独立 Instruments 采集可在复制的 xctestrun 同一环境字典中设置 `SP_TAB_COLOR_PROFILE=1`：每项测量前等待 8 秒供采集器附加宿主，并延长到 200 轮；附件标记 profiling，采样契约必须写入 `profiling:true`，该轮不得合入基线。测试输出 `StickyPagerKit.Validation / DefaultColors / DefaultColorBatch` signpost 标记，包含工作路径和颜色开关，仅用于定位区间，不自动产生动画卡顿指标。本机 P5A 首次 `XCTCPUMetric` 采集出现内部断言，现有基准使用墙钟与物理内存，CPU 调用栈与分配统计另用系统采样工具／Instruments 分开采集，具体成功范围和失败证据保留在验证记录。

P5C1 的 `Scripts/color_repeatability.py` 在上述原夹具上增加独立的 A/A 重复性协议，不改变 P5A 十项测试或其汇总脚本。先构建当前 Release，再冻结 UIKit 宿主、测试包、依赖搜索路径中的产物和四份 xctestrun。四批串行测量 Frames／Flushed 各自的颜色开、关，共 16 项、每项 10 个记录样本；颜色顺序固定为正／反／反／正，四批始终使用同一版本。该协议不是版本 A/B 对照，也不与历史不同设备或夹具的数字合并。

```sh
export SP_RUN_NAME="<新的 P5C1 构建运行名>"
SP_SCOPE=library SP_CONFIGURATION=Release Scripts/validate.sh build-for-testing ENABLE_TESTABILITY=YES
python3 Scripts/color_repeatability.py prepare "Validation/Results/$SP_RUN_NAME" \
  "Validation/Results/<新的 P5C1 实验名>" \
  --device "$SP_SIMULATOR_ID" --developer-dir "$SP_DEVELOPER_DIR" \
  --max-rsd-percent 10 --max-spread-percent 10
python3 Scripts/color_repeatability.py run "Validation/Results/<新的 P5C1 实验名>"
# 只重读完整证据，不重新运行测试：
python3 Scripts/color_repeatability.py summarize "Validation/Results/<P5C1 实验名>"
```

两个阈值必须在采样前显式给出。示例 10% 是实验重复性门槛，不是发布 SLA 或已证明的测量精度。每个路径和颜色模式独立判定：四批中的最大批内相对标准差不超过 `max-rsd-percent`，且 `(最大批均值 − 最小批均值) / 批均值中位数` 不超过 `max-spread-percent`；四组都满足才返回 `stable`。退出码 0 表示本协议内稳定，3 表示完整有效采样但不稳定，1 表示证据无效或执行未完成。波动失败不是 XCTest 功能失败；稳定也不证明加速或无回退，不将十个样本用于尾延迟保证。

协议和每批记录包含源码、冻结产物、工具链、模拟器身份、执行命令、原始 CSV、终态摘要及指纹；每批前后核验产物和源码，结果必须为预期四项通过、无跳过、无预期失败、无运行时警告或已识别诊断。所有墙钟样本原样保留。协议、摘要或 CSV 被修改、缺批、设备不一致或测试失败时拒绝判定，不覆盖已有实验、不自动重试或补样本。运行途中不要修改源码或构建输入；需要修复工具时保留原实验，使用新的构建与实验名。终态保存在 `repeatability.json`／`repeatability.md`，原始结果继续位于忽略目录，不加入 Git。后续 CPU／分配归因、真实显示节拍与真机卡顿验证属于 P5C2，不能从本协议推导。

默认图文颜色的诊断入口仍保留在正式库测试中：`TabBarColorAttributionTests` 提供固定工作量、标题／图标通道隔离及自然动画观察，`TabBarColorSequenceTests` 和 `TabBarTintOrderingTests` 保留已提交的序列与呈现回归。诊断计数、进程 CPU、显示链回调和静态像素具有不同含义，不能互相替代或推导系统卡顿验收。

P5C2～P5C4 的采集脚本、离线分析器、独立 UIButton 夹具及协议已归档到 [实验目录](Validation/Experiments/P5C2-P5C4/README.md)。两个独立 UIButton 夹具不再进入默认 Package 回归，归档脚本测试按需单独执行；失败、断连、未采用候选及历史原始证据继续保留。正式脚本回归命令仍见下文。

TabBar 的职责、行为契约、对应测试及阶段验收见 [P0～P4 契约与验收索引](Validation/SPTabBar-Contract-Acceptance.md)。历史通过只适用于记录的源码与环境，不代表当前版本完整矩阵已重新执行。

验证脚本分别扫描日志中的 `Observation tracking feedback loop detected!` 和 appearance transition 不平衡诊断，不兼容 content configuration 引起的整个 Cell 内容视图替换提示，以及 Auto Layout 的 `Unable to simultaneously satisfy constraints.` 冲突，保存 `runtime-diagnostics.json`；即使 XCTest 通过，出现其中任一诊断也返回非零退出码。摘要分别保留 XCTest 结果、`runtimeDiagnostics` 和 `sourceChangedSinceRun`（包含运行后新增、修改及删除的输入文件），不能以“无此诊断”代替测试通过。诊断修复的对照证据见 [验证记录](Validation/README.md)。脚本自身回归使用 `python3 -m unittest discover -s Scripts/Tests -v`。

同次触摸折返的两项 `ReversingNativePaging` 回归需要连续 HID 路径。普通 XCTest 单段 `press/drag` 无法表达中途反向，因此这两项在没有桥接时明确 skip，不计为通过。使用开发工具 `serve-sim@0.1.48`（不进入库或 Demo 运行时依赖），固定目标 iPad，先完成当前源码的 Demo `build-for-testing`，再在另一终端保持桥接运行：

```sh
SP_SCOPE=demo Scripts/validate.sh build-for-testing
# 保持此进程运行；不要省略目标 UUID。
DEVELOPER_DIR="$SP_DEVELOPER_DIR" npx --yes serve-sim@0.1.48 --no-preview --quiet "$SP_SIMULATOR_ID"
```

```sh
python3 Scripts/validate_native_gestures.py \
  "<同次构建生成的 .xctestrun 绝对路径>" \
  "Validation/Results/<新的运行名>"
DEVELOPER_DIR="$SP_DEVELOPER_DIR" python3 Scripts/summarize_validation.py "Validation/Results/<新的运行名>"
# 只关闭本次目标的桥接，不影响其他模拟器会话。
npx --yes serve-sim@0.1.48 --kill "$SP_SIMULATOR_ID"
```

脚本向测试运行器注入本机桥接地址，触摸经过模拟器 HID 和 UIKit；不直接写分页 offset、translation 或选中索引。非零速度和真实 recognizer 取消由普通 UI 测试覆盖；取消夹具在真实拖动越过半页后禁用 pan，让 UIKit 发送 `.cancelled`，检查恢复原页且不提交选择回调。它与不足半页的正常回弹分开验证。

系统 `UITabBar` 的角标截图和内部标签坐标只作为视觉参照，不对其私有视图副本数量建立测试契约。StickyPagerKit 自身的角标 RTL 方向、内容锚点、文字尺寸、点击和无障碍行为仍由库测试直接断言；图层快照不能替代真实 UI 视觉验收。

Demo 的 `--window-regression` 参数让分页页和标签外观页通过无障碍状态值提供当前 `UIWindowScene` 的实际界面方向，仅供测试诊断。iOS 26+ 同时提供 `interfaceOrientationLocked`（`1` 为场景锁定、`0` 为未锁定、`unknown` 为场景尚不可用），旧系统记录 `unavailable`，不改变方向策略。旋转用例必须等待实际界面方向与目标一致；发送 `XCUIDevice.orientation` 请求或转动 Device Hub 外框不代表旋转已完成。系统容器旋转后的滚动检查按当前可见视口高度计算拖动距离，并保留实际位移断言。真实触摸使用窗口与控件的可见交集，并避开覆盖按钮和浮动工具栏内容；系统工具栏的无障碍容器 frame 可能覆盖整个窗口，不能直接将其上边界当作可触摸区域下边界。各设备的实际通过、失败和未覆盖范围见 [验证记录](Validation/README.md)。

“页面”菜单专项使用 `--window-regression --paging-trace` 记录触摸序号、`pointerScrollEvents` 和 `lastPointerScrollTimestamp`。触摸轨迹只接受 `.touches`，不会把 hover／scroll 携带的区域事件混入触摸样本。触摸专项用例每次只点击一次入口，断言菜单出现、无输入时保持、动作生效，以及取消后的再次打开；收到额外滚轮／触控板输入直接失败，不自动重开菜单、不重试用例、不关闭动画。另设 iPad pointer 用例，验证已送达的滚轮事件不会污染触摸样本；该用例不预设滚轮应当关闭菜单。普通 Demo 不启用这些观测，也不拦截任何事件。

UI 自动化运行期间应由一个执行端独占设备输入；电脑操作和设备交互 MCP 在独立诊断阶段使用，结束交互会话后再启动 XCTest。外部旋转是按下述请求协议串行操作的例外，不能在菜单断言期间滚动设备窗口。若菜单丢失，应同时核对录屏、合成输入记录、App 与 `testmanagerd` 的统一日志；末帧没有菜单不代表入口未响应。CoreDevice 输入通道只能说明事件来源通道，不能单凭它判定具体操作者。

旋转后的系统返回手势使用实际窗口作为坐标锚点，并通过 Demo 现有的触摸记录确认边缘输入确实到达；不能把未收到触摸后的页面不变当作取消返回成功。附件栏高回归保留增长、恢复及页面衔接断言；80 pt 的下界比较仅容纳 `0.000001 pt` 浮点坐标误差，不改变框架的尺寸规则。

对于 `XCUIDevice` 方向事件不能驱动界面、但 Device Hub 的 `Device → Orientation` 菜单可用的环境，可显式使用外部旋转模式。先为目标设备执行 `build-for-testing`（也可用官方 Xcode MCP 的 `BuildProject(buildForTesting: true)`），再运行：

```sh
DEVELOPER_DIR="<实际 Xcode.app 路径>/Contents/Developer" \
python3 Scripts/run_external_rotation.py \
  --xctestrun "<同次构建生成的 .xctestrun 绝对路径>" \
  --device "<模拟器 UUID>" --run-name "<新的验证目录名>"
```

脚本复制 `.xctestrun`，仅在副本的 UI 测试运行器中设置 `SP_UI_EXTERNAL_ROTATION=1`，不修改 scheme 或应用方向策略；可重复传入 `--only-testing Target/Class/testMethod` 缩小范围。电脑操作者须持续读取运行目录的 `rotation-request.json`，根据其中 `orientation`（`1` 竖屏、`2` 倒置竖屏、`3` 左横向、`4` 右横向）操作 **Device → Orientation**，随后将同一请求 JSON 原子写入 `rotation-response.json`。唯一 `id` 防止复用旧确认；120 秒没有确认即失败。脚本只桥接文件，不自行合成系统输入。 使用电脑插件驱动时，Mac 须在整轮测试期间保持解锁；锁屏导致控件无法操作时，不得写入确认，应保留失败／中断证据，解锁后另起运行目录复测。

折叠设备需先按当前屏幕姿态核对菜单与实际场景方向的对应关系，不能直接沿用外屏菜单名称。本机 `24A94232` 运行时的 Duo Open 内屏中，菜单 Landscape Left 对应 App Portrait，Portrait Upside Down 对应 App Landscape Right，Portrait 对应 App Landscape Left；这是该运行时下的同进程实测结果，切换运行时或重启后应重新核实。外部驱动应按请求所需的实际场景方向选择已核验的菜单，并另外记录实际菜单与姿态，原样回写请求，不改动用例的方向预期。

外部确认表示菜单操作完成，或新鲜的 Demo 状态明确显示当前实际场景方向已满足请求；后一种情况须单独记录为无需转向，不能冒充一次实际旋转。Home 画面、历史缓存方向和单纯的窗口宽高不足以走该分支。各旋转用例仍按原超时等待实际场景方向并检查布局、滚动与触摸。外部驱动结果与默认 `XCUIDevice` 路径分别报告，不能将前者通过描述为后者已修复。运行目录保留命令、源码哈希、`rotation-events.jsonl`、日志及 `.xcresult`，结束后仍需执行 `Scripts/summarize_validation.py` 核对终态与 `sourceChangedSinceRun`。

若 Device Hub 的电脑控制读取超时，可先在设备侧栏搜索目标设备名称，选中目标后收起侧栏，再核对方向菜单和实际 App 状态。本机完整设备列表的一次读取耗时约 34.5 秒，筛选 Duo 并收起侧栏后多次读取降到约 0.2～2.8 秒；这是本机诊断观察，不保证适用于其他环境。旋转过渡期间若暂时没有窗口层级，应重新读取确认，不能直接回写完成。正常退出 Device Hub 也可能一并关闭模拟器，应避免在回归中途用退出应用代替读取重试；重启后须重新核对运行时、屏幕姿态和方向映射。具体终态和未覆盖范围以验证记录为准。

脚本默认使用本机 Xcode 26.6 和 iPhone 17 Pro / iOS 26.5 的已知 UDID；其他机器请通过 `SP_DEVELOPER_DIR`、`SP_SIMULATOR_ID` 指定自己的环境。`SP_RUN_NAME` 可指定独立运行目录，每次测试保留工具链、源码 SHA-256、完整日志和 `.xcresult`。生成目录不进入 Git。

最终执行结果及未覆盖范围见 [Validation/README.md](Validation/README.md)。Swift tools 6.3 声明、Swift 6 语言模式、Swift 6.3 编译器通过和 iOS 15 实际运行是不同的验证项。

## 内部架构

公开入口仍是 `PageViewController`，业务页面直接作为它的子控制器。内部采用具体职责组件协作，未引入 `UIPageViewController` 或第三方运行时依赖。

| 组件 | 负责的状态与操作 |
| --- | --- |
| `PageViewController` | 公开 API、UIKit 生命周期和代理入口、视图所有权、页面工厂与 containment 挂载／拆卸；`selectedIndex` 的唯一存储与提交入口 |
| `PageSnapshot` / `PageStore` | 原子验证的标识／标签快照、标识到索引的映射、页面记录、LRU 候选、正文位置历史和运行时绑定选择；不调用业务数据源或 UIKit containment |
| `PageSelectionCoordinator` | 类型化的快照／选择请求、同步排队与代次校验、appearance 配对、交互取消和选中提交顺序 |
| `PagingProgress` | 同一份标识、索引、代次和进度数据，按既有顺序更新标签指示器并通知代理；不提交选中状态 |
| `PageLayoutCoordinator` / `PageGeometry` | 当前配置的测量与几何计算、布局重入保护、尺寸转场保护、安全区域和绑定布局事务 |
| `VerticalScrollCoordinator` | Header 折叠、绑定和重新发现、纵向手势与惯性、横向分页时的纵向交接；通过 store 保存位置历史 |
| `PagingScrollView` | 原生横向滚动与起拖时的嵌套横向手势仲裁 |
| `ScrollBinding` / `PageSafeArea` | 框架贡献的 inset 和安全区域管理、业务设置保留及解绑恢复 |

协调器弱引用容器；异步动画和滚动观察回调也使用弱引用。页面缓存淘汰只释放实例，删除稳定标识才清除位置历史和运行时绑定选择。重入请求仍在外层操作及 appearance 配对完成后同步执行，不通过异步派发改变既有回调时机。几何只用于当前布局事务，不跨业务回调长期缓存。

该分层保留了标签点击、程序化切页、交互式切页的既有区别：相邻页面可以滚动动画切换，跨多页直接定位，同目标标签重复点击延续当前选择动画；取消转场不提交候选页。后续若评估其他分页实现，应先对照这些契约验证，不能只替换滚动视图。

标签栏继续以 `TabBar` 为公开入口，使用 Collection View 复用内容视图。内部按以下边界组织：

| 组件 | 负责的状态与操作 |
| --- | --- |
| `TabBar` | 公开 API 与 override 分发、唯一的已提交 `selectedIndex`、业务代理调用、附件与视图所有权、布局协调、指示器扩展点 |
| `TabBarContentEnvironment` | 单次解析的环境值、内置字体及图文尺寸规则、默认／自定义内容配置生成；接收点击闭包，不持有标签栏 |
| `TabBarContentItem` / `TabBarContentContext` | 只读单项快照与显式环境；隔离可变 Item／标签栏，外观按读取复制 |
| `TabBarContentResolver` | 有界逐项配置与测量复用、自动测量宿主、revision、候选宽度与已应用快照、有效几何比较；测量不提交 Collection View 布局，不持有容器或业务代理 |
| `TabBarPresentationCoordinator` | 点击请求代次、待提交 Item、互斥的静止／程序化动画／分页进度状态、动画时钟与接管起点；输出同一帧的指示器几何、内容偏移及进度 |
| `TabBarLayout` / `TabContentConfiguration` | 既有宽度分配、RTL 排列、可见属性查询，以及可兼容内容视图的复用、点击和无障碍呈现 |

呈现协调器不保存第二份已提交选择。点击候选可以先显示预览，逻辑选择、无障碍选中和 `didSelect` 仍遵守容器提交契约；程序化选择不发送点击事件。动画和分页共用帧计算，应用偏移期间避免滚动代理重复更新指示器；中断后的旧动画不能结束新一代动画。候选宽度测量与当前显示配置分离，内容几何不变时保留动画、分页进度和手动偏移。

属性通知通过内部 `TabBarChange` 区分内容、装饰、无障碍、单项呈现和指示器变化，并携带 Item 身份。仅对 `.standard` 中依赖明确的装饰、无障碍和角标颜色采用轻量刷新；仍复核业务指示器端点几何。选中 Item 的 Appearance 是整栏外观，字体等变化继续完整刷新；`.custom` 的代理使用单项与环境快照，框架按身份管理有界配置与测量缓存，外部依赖变化使用 `reloadContent()`。内部 `refreshStatistics` 提供累计测量批次、内容代理调用与 Cell 配置次数，供诊断前后增量；这些计数不等于耗时或布局次数。P4B 引入逐项复用与内容代理契约调整，未增加延迟提交。

布局提交按视口与附件、内容测量与 Collection View 几何、运动状态与偏移、最终指示器与边缘渐隐的顺序执行。提交中途的同步滚动回调不提前呈现指示器或边缘遮罩；切页入口仍同步完成待处理布局，并保留 `layoutSubviews` 的 override 分发。内容与视口同时变化时沿用内容刷新策略：没有动画或对齐请求则保留并限制手动偏移；仅视口变化时继续对齐选中项。候选宽度测量不提交当前显示几何，未增加异步布局队列；P4B 的内容代理契约调整独立于布局提交阶段。

该拆分参考了 [Tabman 的组件分工与统一进度更新方式](https://github.com/uias/Tabman/tree/b666020935dbd1c3fb5a97ad96f0fe7444c907a6/Sources/Tabman/Bar)，未引入 Tabman／Pageboy 依赖。默认内容样式仍按分页进度过半离散切换；P4C 为自定义配置提供显式开启的连续选择进度，Demo 使用其呈现描边与背景变化，P4D 增加内置淡化与指示器拉伸预设，P4E-A／B 增加默认图文可选连续颜色，P4E-C 增加与命中和布局几何分离的内容缩放，P4E-D 增加独立程序动画方式及有界状态与弹簧呈现的分离，字体与图片仍离散切换。P3 与 P4A 保持公开 API，P4B 按上述迁移说明调整内容代理，P4C／P4D／P4E 增加兼容的可选呈现能力；不据此承诺耗时或帧率提升。

## 目录

- `Sources/StickyPagerKit`：Container、Interfaces、TabBar、Layout、Internal。
- `Tests/StickyPagerKitTests`：由根目录 Swift Package 管理的纯状态计算及 UIKit 行为测试。
- `Tests/UIKitTestHost`：模拟器库测试专用的最小 UIKit 应用，仅提供 application／scene 生命周期。
- `Examples/StickyPagerDemo`：应用、完整最小接入、Demo 单元测试和 UI 测试工程。
- `Scripts`：可复现验证和结果汇总脚本。
- `Validation`：验证记录与本地产物。

当前首版不包含网络、登录、个人资料模型、任意深度的多级分页或 Header 自动测高。Header 高度由接入方显式提供。iOS 15 实际运行、真机、VoiceOver 全流程与性能基准需在相应环境独立验证。
