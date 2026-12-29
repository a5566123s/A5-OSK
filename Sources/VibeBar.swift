import AppKit
import Carbon
import Combine

final class VibeBar: NSView {
    // Outer insets, two page arrows, an add button and one compact key.
    static let minimumWidth: CGFloat = 8 + 3 * (34 + 3) + 40 + 3
    struct Key {
        let label: String
        let help: String
        let width: CGFloat
        let item: VibeItem

        init(_ label: String, _ help: String, _ width: CGFloat, _ code: Int, _ flags: CGEventFlags = []) {
            self.label = label
            self.help = help
            self.width = width
            item = .key(Shortcut(CGKeyCode(code), flags))
        }
        init(_ item: Shortcut, name: String?) {
            if name == nil, let preset = VibeBar.keys.first(where: { $0.item == .key(item) }) {
                self = preset
                return
            }
            self.item = .key(item)
            label = name ?? item.title
            help = name.map { $0 + " · " + item.title } ?? item.title
            width = Self.width(for: label)
        }

        init(macro: TextMacro) {
            item = .macro(macro.id)
            label = macro.name
            help = "输入文本宏「" + label + "」"
            width = Self.width(for: label)
        }

        private static func width(for label: String) -> CGFloat {
            let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
            return min(144, max(40, ceil((label as NSString).size(withAttributes: [.font: font]).width) + 20))
        }
    }

    static let keys = [
        Key("Esc", "Esc · 取消", 46, kVK_Escape),
        Key("Tab", "Tab · 补全或切换焦点", 46, kVK_Tab),
        Key("↑", "上方向键", 36, kVK_UpArrow),
        Key("↓", "下方向键", 36, kVK_DownArrow),
        Key("粘贴", "粘贴 · ⌘V", 52, kVK_ANSI_V, .maskCommand),
        Key("⇧↩", "Shift + Enter · 常用于换行", 50, kVK_Return, .maskShift),
        Key("Enter", "Enter · 确认或发送", 60, kVK_Return)
    ]

    private let library: ShortcutLibrary
    private weak var keyboard: Keyboard?
    private var macroSubscription: AnyCancellable?
    private var limit: CGFloat = 600
    private var page = 0
    private var ghost: Tile?
    private var pageArrows = [Tile]()
    private(set) var buttons = [Tile]()
    var send: ((Stroke) -> Void)?
    var onLayoutChange: (() -> Void)?
    var onCustom: (() -> Void)?

    init(defaults: UserDefaults) {
        library = ShortcutLibrary(defaults: defaults, scope: .vibe)
        super.init(frame: NSRect(x: 0, y: 0, width: 0, height: 36))
        reload()
    }

    required init?(coder: NSCoder) { fatalError() }

    func bindMacros(to keyboard: Keyboard) {
        self.keyboard = keyboard
        macroSubscription = keyboard.textLibrary.macrosChanged.sink { [weak self] in self?.refresh() }
        refresh()
    }

    private func macro(_ id: UUID) -> TextMacro? {
        keyboard?.textLibrary.macros.first { $0.id == id }
    }

    private func addMacro(_ id: UUID) {
        guard macro(id) != nil else { return }
        let item = VibeItem.macro(id)
        if !library.vibeItems.contains(item) { library.vibeItems.insert(item, at: 0) }
        show(item)
    }

    func editMacro(_ item: TextMacro?) {
        keyboard?.editVibeMacro(item) { [weak self] id in self?.addMacro(id) }
    }

    private func macroMenu(_ id: UUID) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(StatusMenu.Command("编辑文本宏…", icon: "pencil") { [weak self] in
            guard let self, let value = macro(id) else { return }
            editMacro(value)
        })
        menu.addItem(StatusMenu.Command("从快捷栏移除", icon: "minus.circle") { [weak self] in
            self?.library.vibeItems.removeAll { $0 == .macro(id) }
            self?.refresh()
        })
        return menu
    }

    func fit(maxWidth: CGFloat) {
        let next = min(600, maxWidth)
        guard limit != next else { return }
        limit = next
        reload()
    }

    private func propose(_ item: Shortcut) {
        ShortcutNameEditor.shared.edit(item: item, library: library, adding: true) { [weak self] in
            self?.refresh(showing: item)
        }
    }

    func refresh(showing item: Shortcut? = nil) {
        show(item.map(VibeItem.key))
    }

    private func show(_ item: VibeItem?) {
        reload(showing: item)
        onLayoutChange?()
        keyboard?.center?.refreshVibe(showing: item)
    }

    private(set) var picker: VibePicker?

    private weak var pickerAnchor: Tile?
    func dismissPicker(in view: NSView) {
        if pickerAnchor?.isDescendant(of: view) == true { picker?.dismiss() }
    }

    func togglePicker(from plus: Tile) {
        if let picker { picker.dismiss(); return }
        guard let window = plus.window, window.isVisible, !plus.isHiddenOrHasHiddenAncestor, let screen = window.screen else { return }
        typealias Entry = VibePicker.Entry
        var primary: [VibePicker.Section: Entry] = [
            .keys: Entry("自定义按键") { [weak self] in self?.onCustom?() },
            .macros: Entry("新建文本宏") { [weak self] in self?.editMacro(nil) }
        ]
        let missing = library.missingPresets
        if let first = missing.first {
            primary[.presets] = Entry("恢复全部") { [weak self] in
                guard let self else { return }
                for (_, item) in missing { library.restore(item) }
                refresh(showing: first.1)
            }
        }
        let pinned = Set(library.vibeItems)
        let presets = Self.keys.compactMap { key -> Entry? in
            guard let item = key.item.shortcut else { return nil }
            return Entry(key.label, pinned: pinned.contains(key.item)) { [weak self] in
                self?.library.restore(item)
                self?.refresh(showing: item)
            }
        }
        let macros = (keyboard?.textLibrary.macros ?? []).map { macro in
            let id = macro.id
            return Entry(macro.name, pinned: pinned.contains(.macro(id))) { [weak self] in self?.addMacro(id) }
        }
        let suggestions = [
            ("复制", Shortcut(8)), ("撤销", Shortcut(6)), ("全选", Shortcut(0)), ("保存", Shortcut(1)),
            ("终端中断", Shortcut(8, .maskControl)), ("反向 Tab", Shortcut(48, .maskShift)),
            ("退格", Shortcut(51, [])), ("左方向键", Shortcut(123, [])), ("右方向键", Shortcut(124, []))
        ]
        let current = Set(library.ordered)
        let keys = suggestions.filter { !current.contains($0.1) }.map { name, item in
            Entry(name, detail: item.title) { [weak self] in self?.propose(item) }
        }
        let anchor = window.convertToScreen(plus.convert(plus.bounds, to: nil))
        let layout = VibePicker.Layout(anchor: anchor, screen: screen.visibleFrame, zoom: window === self.window ? window.frame.height / 36 : plus.frame.height / 50)
        let panel = VibePicker(groups: [.keys: keys, .macros: macros, .presets: presets], primary: primary, layout: layout)
        pickerAnchor = plus
        picker = panel
        panel.onDismiss = { [weak self, weak plus] in
            self?.picker = nil
            plus?.selected = false
        }
        plus.selected = true
        panel.present(from: plus)
    }

    private func reload(showing item: VibeItem? = nil) {
        picker?.dismiss()
        ghost = nil
        subviews = []
        buttons = []
        pageArrows = []
        let order = library.vibeItems
        let keys = order.compactMap { item -> Key? in
            switch item {
            case .key(let shortcut): return Key(shortcut, name: library.name(shortcut))
            case .macro(let id): return macro(id).map(Key.init(macro:))
            }
        }
        // The launcher is constructed before the shared macro library is attached.
        if keyboard != nil && keys.count != order.count { library.vibeItems = keys.map(\.item) }
        let gap: CGFloat = 3
        let control: CGFloat = 34
        let available = limit - 8 - (control + gap)
        let paging = keys.reduce(CGFloat(0)) { $0 + $1.width + gap } > available
        let widest = keys.map { $0.width }.max() ?? 40
        let keySpace = paging ? available - 2 * (control + gap) : available
        let capacity = paging ? max(1, Int(keySpace / (widest + gap))) : max(1, keys.count)
        let pages = max(1, (keys.count + capacity - 1) / capacity)
        if let item, let index = keys.firstIndex(where: { $0.item == item }) { page = index / capacity }
        page = min(page, pages - 1)
        let start = page * capacity
        var x: CGFloat = 5
        func tile(_ title: String, _ help: String, _ width: CGFloat, _ size: CGFloat) -> Tile {
            let button = Tile(frame: NSRect(x: x, y: 2, width: width, height: 32))
            button.style = .launcherKey
            button.title = title
            button.size = size
            button.toolTip = help
            button.setAccessibilityElement(true)
            button.setAccessibilityRole(.button)
            button.setAccessibilityLabel(help)
            addSubview(button)
            x = button.frame.maxX + gap
            return button
        }
        for (slot, key) in keys.dropFirst(start).prefix(capacity).enumerated() {
            let font: CGFloat = ["↑", "↓", "←", "→", "⇧↩"].contains(key.label) ? 17 : 13
            // Leave both page arrows and the add button reachable at large zoom.
            let width = min(key.width, keySpace - gap)
            let action = key.item
            let hint = action.shortcut == nil ? "右键编辑或移除" : "右键重命名或删除"
            let button = tile(key.label, key.help + " · 拖动排序，" + hint, width, font)
            button.isReturnKey = action == .key(Shortcut(CGKeyCode(kVK_Return), []))
            button.action = { [weak self, weak button] in
                guard let self, button?.superview === self, !isHidden, window?.isVisible == true else { return }
                switch action {
                case .key(let shortcut): send?(shortcut.stroke)
                case .macro(let id): keyboard?.insertVibeMacro(id)
                }
            }
            switch action {
            case .key(let shortcut):
                button.menu = library.menu(for: shortcut) { [weak self] in self?.refresh(showing: shortcut) }
            case .macro(let id):
                button.menu = macroMenu(id)
            }
            buttons.append(button)
            button.onReorder = { [weak self] point, finished in
                self?.reorder(action, slot: slot, start: start, count: keys.count,
                              point: point, finished: finished)
            }
        }
        if paging {
            for (title, delta, name) in [("‹", -1, "上一页"), ("›", 1, "下一页")] {
                let arrow = tile(title, name + " · 第 \(page + 1)/\(pages) 页 · 拖到这里跨页移动", control, 20)
                pageArrows.append(arrow)
                arrow.action = { [weak self] in
                    guard let self else { return }
                    page = (page + delta + pages) % pages
                    refresh()
                }
            }
        }
        let plus = tile("＋", "添加 Vibe Coding 按键或文本宏", control, 17)
        plus.action = { [weak self, weak plus] in
            guard let self, let plus, plus.superview === self else { return }
            togglePicker(from: plus)
        }
        setFrameSize(NSSize(width: x + 3, height: 36))
        slots = buttons.map { $0.frame }
    }

    private var slots: [NSRect] = []

    private func reorder(_ item: VibeItem, slot: Int, start: Int, count: Int, point: CGPoint, finished: Bool) {
        guard slots.indices.contains(slot), let last = slots.last else { return }
        let arrow = pageArrows.first { $0.frame.contains(point) }
        let overKeys = bounds.insetBy(dx: -3, dy: -8).contains(point) && point.x <= last.maxX + 2
        let target = slots.firstIndex { point.x < $0.maxX + 1.5 } ?? slots.count - 1
        let valid = overKeys || arrow != nil
        if finished {
            if valid {
                var destination = start + target
                if let arrow {
                    destination = arrow === pageArrows.first ? (start + count - 1) % count : (start + slots.count) % count
                }
                var order = library.vibeItems
                if let from = order.firstIndex(of: item), order.indices.contains(destination), from != destination {
                    order.remove(at: from)
                    order.insert(item, at: destination)
                    library.vibeItems = order
                }
            }
            show(item)
            return
        }
        let original = buttons[slot]
        if ghost == nil {
            let copy = Tile(frame: original.frame)
            copy.style = .launcherKey
            copy.size = original.size
            copy.title = original.title
            copy.selected = true
            original.alphaValue = 0.12
            addSubview(copy)
            ghost = copy
        }
        ghost?.alphaValue = valid ? 0.95 : 0.4
        ghost?.setFrameOrigin(NSPoint(x: point.x - original.frame.width / 2, y: 2))
        for tile in pageArrows {
            tile.selected = tile === arrow
        }
        // Keep the dragged view fixed so the displacement stays relative to the original press.
        for (index, button) in buttons.enumerated() where index != slot {
            var x = slots[index].minX
            if overKeys && index > slot && index <= target { x -= original.frame.width + 3 }
            if overKeys && index < slot && index >= target { x += original.frame.width + 3 }
            button.setFrameOrigin(NSPoint(x: x, y: 2))
        }
    }

    override func mouseDown(with event: NSEvent) {}
}
