import UIKit

/// 一次性验证的页面快照；标识、标签和索引映射始终一起替换。
@MainActor
internal struct PageSnapshot {
    let identifiers: [AnyHashable]
    let items: [TabBarItem]
    var topBounceBehaviors: [AnyHashable: TopBounceBehavior] = [:]
    private let indices: [AnyHashable: Int]

    static let empty = PageSnapshot(identifiers: [], items: [])!

    init?(identifiers: [AnyHashable], items: [TabBarItem]) {
        guard identifiers.count == items.count else {
            return nil
        }
        guard Set(items.map(ObjectIdentifier.init)).count == items.count else {
            NSLog("StickyPagerKit: reloadData 拒绝重复标签对象")
            return nil
        }
        guard Set(identifiers).count == identifiers.count else {
            NSLog("StickyPagerKit: reloadData 拒绝重复页面标识")
            return nil
        }
        self.identifiers = identifiers
        self.items = items
        indices = Dictionary(uniqueKeysWithValues: identifiers.enumerated().map { ($0.element, $0.offset) })
    }

    func index(of identifier: AnyHashable) -> Int? {
        indices[identifier]
    }
}

/// 只管理页面数据和保留策略；创建、挂载及解绑由容器在正确的 UIKit 时序执行。
@MainActor
internal final class PageStore {
    private(set) var snapshot = PageSnapshot.empty
    private(set) var records: [AnyHashable: PageRecord] = [:]
    struct ReadingState {
        weak var source: PageStore?
        let selected: AnyHashable
        let positions: [AnyHashable: CGFloat]
    }

    // 只保存标识与位移，淘汰整个内层容器时不保留控制器、视图或绑定。
    var nestedReadingStates: [AnyHashable: ReadingState] = [:]
    var pendingReadingState: ReadingState?

    func readingState(selectedIndex: Int?) -> ReadingState? {
        guard let selectedIndex,
              snapshot.identifiers.indices.contains(selectedIndex) else {
            // 空分页也可能被再次淘汰，此次保留快照的实例已发生变化。
            var state = pendingReadingState
            state?.source = self
            return state
        }
        return ReadingState(source: self, selected: snapshot.identifiers[selectedIndex], positions: positions)
    }

    func restorePositions(_ state: ReadingState) {
        for (id, position) in state.positions where snapshot.index(of: id) != nil {
            positions[id] = position
        }
    }

    private var positions: [AnyHashable: CGFloat] = [:]
    private var bindingSelections: [AnyHashable: ScrollViewBindingSelection] = [:]
    private var topBounceOverrides: [AnyHashable: TopBounceBehavior] = [:]
    private var accessCounter: UInt = 0

    func apply(_ snapshot: PageSnapshot) {
        positions = positions.filter { snapshot.index(of: $0.key) != nil }
        nestedReadingStates = nestedReadingStates.filter { snapshot.index(of: $0.key) != nil }
        bindingSelections = bindingSelections.filter { snapshot.index(of: $0.key) != nil }
        topBounceOverrides = topBounceOverrides.filter { snapshot.index(of: $0.key) != nil }
        self.snapshot = snapshot
    }

    func topBounceBehavior(for identifier: AnyHashable) -> TopBounceBehavior? {
        topBounceOverrides[identifier] ?? snapshot.topBounceBehaviors[identifier]
    }

    func setTopBounceBehavior(_ behavior: TopBounceBehavior?, for identifier: AnyHashable) {
        guard snapshot.index(of: identifier) != nil else {
            return
        }
        topBounceOverrides[identifier] = behavior
    }

    func advanceAccess() {
        accessCounter &+= 1
    }

    func accessRecord(_ identifier: AnyHashable) -> PageRecord? {
        let record = records[identifier]
        record?.access = accessCounter
        return record
    }

    func insert(_ record: PageRecord) {
        record.access = accessCounter
        records[record.identifier] = record
    }

    func remove(_ identifier: AnyHashable) -> PageRecord? {
        // 淘汰实例保留业务位置和运行时绑定选择；仅快照删除标识时清除历史。
        records.removeValue(forKey: identifier)
    }

    func position(for identifier: AnyHashable) -> CGFloat? {
        positions[identifier]
    }

    func setPosition(_ value: CGFloat, for identifier: AnyHashable) {
        positions[identifier] = value
    }

    func clampPosition(for identifier: AnyHashable, maximum: CGFloat) {
        positions[identifier] = min(positions[identifier] ?? 0, maximum)
    }

    func bindingSelection(for identifier: AnyHashable) -> ScrollViewBindingSelection? {
        bindingSelections[identifier]
    }

    func setBindingSelection(_ value: ScrollViewBindingSelection, for identifier: AnyHashable) {
        bindingSelections[identifier] = value
    }

    func evictionCandidates(protecting identifiers: Set<AnyHashable>) -> [PageRecord] {
        records.values.filter { !identifiers.contains($0.identifier) }.sorted { $0.access < $1.access }
    }
}
