import AppKit
import Carbon

/// The command strip sends individual keystrokes, never clipboard text or macros.
final class VibeBar: NSView {
    // Outer insets, two page arrows, an add button and one compact key.
    static let minimumWidth: CGFloat = 8 + 3 * (34 + 3) + 40 + 3
    struct Key {
        let label: String
        let help: String
        let width: CGFloat
        let shortcut: Shortcut

        init(_ label: String, _ help: String, _ width: CGFloat, _ code: Int, _ flags: CGEventFlags = []) {
            self.label = label
            self.help = help
            self.width = width
            shortcut = Shortcut(CGKeyCode(code), flags)
        }
        init(_ item: Shortcut, name: String?) {
            if name == nil, let preset = VibeBar.keys.first(where: { $0.shortcut == item }) {
                self = preset
                return
            }
            shortcut = item
            label = name ?? item.title
            help = name.map { $0 + " · " + item.title } ?? item.title
            let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
            width = min(144, max(40, ceil((label as NSString).size(withAttributes: [.font: font]).width) + 20))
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
        reload(showing: item)
        onLayoutChange?()
    }

    private func addMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(StatusMenu.Command("自定义按键…", icon: "keyboard") { [weak self] in self?.onCustom?() })
        let missing = library.missingPresets
        if !missing.isEmpty {
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: "恢复已删除的默认键"))
            for (name, item) in missing {
                menu.addItem(StatusMenu.Command(name, icon: "arrow.counterclockwise") { [weak self] in
                    self?.library.restore(item)
                    self?.refresh(showing: item)
                })
            }
            if missing.count > 1 {
                menu.addItem(StatusMenu.Command("恢复全部已删默认键", icon: "arrow.counterclockwise") { [weak self] in
                    for (_, item) in missing { self?.library.restore(item) }
                    self?.refresh(showing: missing[0].1)
                })
            }
        }
        let suggestions = [
            ("复制", Shortcut(8)), ("撤销", Shortcut(6)), ("全选", Shortcut(0)), ("保存", Shortcut(1)),
            ("终端中断", Shortcut(8, .maskControl)), ("反向 Tab", Shortcut(48, .maskShift)),
            ("退格", Shortcut(51, [])), ("左方向键", Shortcut(123, [])), ("右方向键", Shortcut(124, []))
        ]
        let current = Set(library.ordered)
        let available = suggestions.filter { !current.contains($0.1) }
        if !available.isEmpty {
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: "常用按键"))
            for (name, item) in available {
                menu.addItem(StatusMenu.Command(name + "    " + item.title, icon: "plus") { [weak self] in self?.propose(item) })
            }
        }
        return menu
    }

    private func reload(showing item: Shortcut? = nil) {
        ghost = nil
        subviews = []
        buttons = []
        pageArrows = []
        let keys = library.ordered.map { Key($0, name: library.name($0)) }
        let gap: CGFloat = 3
        let control: CGFloat = 34
        let available = limit - 8 - (control + gap)
        let paging = keys.reduce(CGFloat(0)) { $0 + $1.width + gap } > available
        let widest = keys.map { $0.width }.max() ?? 40
        let keySpace = paging ? available - 2 * (control + gap) : available
        let capacity = paging ? max(1, Int(keySpace / (widest + gap))) : max(1, keys.count)
        let pages = max(1, (keys.count + capacity - 1) / capacity)
        if let item, let index = keys.firstIndex(where: { $0.shortcut == item }) { page = index / capacity }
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
            let button = tile(key.label, key.help + " · 拖动排序，右键重命名或删除", width, font)
            button.isReturnKey = key.shortcut == Shortcut(CGKeyCode(kVK_Return), [])
            button.action = { [weak self] in
                guard let self, !isHidden, window?.isVisible == true else { return }
                send?(key.shortcut.stroke)
            }
            button.menu = library.menu(for: key.shortcut) { [weak self] in
                self?.refresh(showing: key.shortcut)
            }
            buttons.append(button)
            button.onReorder = { [weak self] point, finished in
                self?.reorder(key.shortcut, slot: slot, start: start, count: keys.count,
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
        let plus = tile("＋", "添加 Vibe Coding 按键", control, 17)
        plus.menu = addMenu()
        plus.action = { [weak plus] in
            guard let plus else { return }
            plus.menu?.popUp(positioning: nil, at: NSPoint(x: 0, y: plus.bounds.maxY), in: plus)
        }
        setFrameSize(NSSize(width: x + 3, height: 36))
        slots = buttons.map { $0.frame }
    }

    private var slots: [NSRect] = []

    private func reorder(_ item: Shortcut, slot: Int, start: Int, count: Int, point: CGPoint, finished: Bool) {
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
                library.move(item, to: destination)
            }
            refresh(showing: item)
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
