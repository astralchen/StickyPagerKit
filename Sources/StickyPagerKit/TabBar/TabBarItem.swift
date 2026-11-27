import UIKit

/// 标签内容。对象身份标识标签；所有属性均在主线程修改并自动刷新宿主。
@MainActor
public final class TabBarItem: UIBarItem {
    private var storedTitle: String? = nil
    public override var title: String? {
        get { storedTitle }
        set { storedTitle = newValue; changed() }
    }

    private var storedImage: UIImage? = nil
    public override var image: UIImage? {
        get { storedImage }
        set { storedImage = newValue; changed() }
    }

    public var selectedImage: UIImage? {
        didSet { changed() }
    }

    private var storedIsEnabled: Bool = true
    public override var isEnabled: Bool {
        get { storedIsEnabled }
        set { storedIsEnabled = newValue; changed() }
    }

    /// nil 隐藏、空字符串显示圆点，其余值显示文本。
    public var badgeValue: String? {
        didSet { changed() }
    }

    public var badgeColor: UIColor? {
        didSet { changed(.itemPresentation) }
    }

    private var storedAccessibilityLabel: String? = nil
    public override var accessibilityLabel: String? {
        get { storedAccessibilityLabel }
        set { storedAccessibilityLabel = newValue; changed(.accessibility) }
    }

    private var storedAccessibilityHint: String? = nil
    public override var accessibilityHint: String? {
        get { storedAccessibilityHint }
        set { storedAccessibilityHint = newValue; changed(.accessibility) }
    }

    private var storedAppearance: TabBarAppearance?
    /// 赋值时复制；nil 表示采用宿主标签栏的外观。
    public var standardAppearance: TabBarAppearance? {
        get { storedAppearance }
        set {
            storedAppearance?.detach(self)
            storedAppearance = newValue.map { TabBarAppearance(barAppearance: $0) }
            storedAppearance?.attach(self)
            changed(affectsEnvironment: true)
        }
    }

    private let hosts = NSHashTable<TabBar>.weakObjects()

    public init(title: String?, image: UIImage? = nil, selectedImage: UIImage? = nil) {
        self.selectedImage = selectedImage
        super.init()
        self.title = title
        self.image = image
    }

    private var storedTag = 0
    public override var tag: Int {
        get { storedTag }
        set { storedTag = newValue; changed() }
    }

    private var titleAttributes: [UInt: [NSAttributedString.Key: Any]] = [:]
    internal var contentTitleAttributes: [UInt: [NSAttributedString.Key: Any]] {
        titleAttributes
    }

    public override init() {
        super.init()
    }

    public required init?(coder: NSCoder) {
        // UIBarItem 是抽象基类；具体属性及归档由本类实现。
        super.init()
        title = coder.decodeObject(forKey: "title") as? String
        image = coder.decodeObject(forKey: "image") as? UIImage
        isEnabled = coder.containsValue(forKey: "enabled") ? coder.decodeBool(forKey: "enabled") : true
        tag = coder.decodeInteger(forKey: "tag")
        accessibilityLabel = coder.decodeObject(forKey: "accessibilityLabel") as? String
        accessibilityHint = coder.decodeObject(forKey: "accessibilityHint") as? String
        landscapeImagePhone = coder.decodeObject(forKey: "landscape") as? UIImage
        largeContentSizeImage = coder.decodeObject(forKey: "largeImage") as? UIImage
        imageInsets = coder.decodeUIEdgeInsets(forKey: "imageInsets")
        landscapeImagePhoneInsets = coder.decodeUIEdgeInsets(forKey: "landscapeInsets")
        largeContentSizeImageInsets = coder.decodeUIEdgeInsets(forKey: "largeInsets")
        if let attributes = coder.decodeObject(forKey: "titleAttributes") as? [String: [String: Any]] {
            for (key, value) in attributes {
                if let raw = UInt(key) {
                    titleAttributes[raw] = Dictionary(uniqueKeysWithValues: value.map { (
                        NSAttributedString.Key($0.key),
                        $0.value
                    ) })
                }
            }
        }
        selectedImage = coder.decodeObject(forKey: "selectedImage") as? UIImage
        badgeValue = coder.decodeObject(forKey: "badgeValue") as? String
        badgeColor = coder.decodeObject(forKey: "badgeColor") as? UIColor
        standardAppearance = coder.decodeObject(of: TabBarAppearance.self, forKey: "appearance")
    }

    public override func encode(with coder: NSCoder) {
        coder.encode(title, forKey: "title")
        coder.encode(image, forKey: "image")
        coder.encode(isEnabled, forKey: "enabled")
        coder.encode(tag, forKey: "tag")
        coder.encode(accessibilityLabel, forKey: "accessibilityLabel")
        coder.encode(accessibilityHint, forKey: "accessibilityHint")
        coder.encode(landscapeImagePhone, forKey: "landscape")
        coder.encode(largeContentSizeImage, forKey: "largeImage")
        coder.encode(imageInsets, forKey: "imageInsets")
        coder.encode(landscapeImagePhoneInsets, forKey: "landscapeInsets")
        coder.encode(largeContentSizeImageInsets, forKey: "largeInsets")
        let attributes = Dictionary(uniqueKeysWithValues: titleAttributes.map { key, value in
            (String(key), Dictionary(uniqueKeysWithValues: value.map { ($0.key.rawValue, $0.value) }))
        })
        coder.encode(attributes, forKey: "titleAttributes")
        coder.encode(selectedImage, forKey: "selectedImage")
        coder.encode(badgeValue, forKey: "badgeValue")
        coder.encode(badgeColor, forKey: "badgeColor")
        coder.encode(standardAppearance, forKey: "appearance")
    }

    private var storedLandscapeImagePhone: UIImage? = nil
    public override var landscapeImagePhone: UIImage? {
        get { storedLandscapeImagePhone }
        set { storedLandscapeImagePhone = newValue; changed() }
    }

    private var storedImageInsets: UIEdgeInsets = .zero
    public override var imageInsets: UIEdgeInsets {
        get { storedImageInsets }
        set { storedImageInsets = newValue; changed() }
    }

    private var storedLandscapeImagePhoneInsets: UIEdgeInsets = .zero
    public override var landscapeImagePhoneInsets: UIEdgeInsets {
        get { storedLandscapeImagePhoneInsets }
        set { storedLandscapeImagePhoneInsets = newValue; changed() }
    }

    private var storedLargeContentSizeImage: UIImage? = nil
    public override var largeContentSizeImage: UIImage? {
        get { storedLargeContentSizeImage }
        set { storedLargeContentSizeImage = newValue; changed(.accessibility) }
    }

    private var storedLargeContentSizeImageInsets: UIEdgeInsets = .zero
    public override var largeContentSizeImageInsets: UIEdgeInsets {
        get { storedLargeContentSizeImageInsets }
        set { storedLargeContentSizeImageInsets = newValue; changed(.accessibility) }
    }

    /// 单项文字属性优先于栏级状态外观；支持字体、前景色和阴影。
    public override func setTitleTextAttributes(
        _ attributes: [NSAttributedString.Key: Any]?,
        for state: UIControl.State
    ) {
        titleAttributes[state.rawValue] = attributes
        changed()
    }

    public override func titleTextAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any]? {
        titleAttributes[state.rawValue]
    }

    internal func attach(_ bar: TabBar) {
        hosts.add(bar)
    }

    internal func detach(_ bar: TabBar) {
        hosts.remove(bar)
    }

    internal func indicatorDidChange() {
        changed(.indicatorGeometry, affectsEnvironment: true)
    }

    internal func indicatorAppearanceDidChange() {
        changed(.indicatorAppearance, affectsEnvironment: true)
    }

    internal func appearanceDidChange(_ reason: TabBarChange = .content) {
        // 选中 Item 的 Appearance 是整栏外观，不能按单项显示属性处理。
        changed(reason, affectsEnvironment: true)
    }

    private func changed(_ reason: TabBarChange = .content, affectsEnvironment: Bool = false) {
        for bar in hosts.allObjects {
            bar.itemDidChange(self, reason: reason, affectsEnvironment: affectsEnvironment)
        }
    }
}

@MainActor
public protocol TabBarDelegate: AnyObject {
    func tabBar(_ tabBar: TabBar, shouldSelect item: TabBarItem) -> Bool
    func tabBar(_ tabBar: TabBar, didSelect item: TabBarItem)
}

public extension TabBarDelegate {
    func tabBar(_ tabBar: TabBar, shouldSelect item: TabBarItem) -> Bool {
        true
    }

    func tabBar(_ tabBar: TabBar, didSelect item: TabBarItem) {}
}
