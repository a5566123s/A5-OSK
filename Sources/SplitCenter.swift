import AppKit

/// Uses only the gap between the two hands. The keyboard's symbol strip, Fn
/// row and candidate overlay stay outside this view on every page.
final class SplitCenter: NSView {
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    private weak var keyboard: Keyboard?
    private let library: ShortcutLibrary
    private(set) var mode = SplitMode.blank
    private var choosing = false
    private var selecting = false
    private var vibePage = 0
    private var pad: SplitPad?
    private var header = NSRect.zero
    private var compact: Bool { bounds.width < 165 }
    private var gap: CGFloat { min(10, max(3, (bounds.width / 52).rounded()), floor(bounds.height / 30)) }
    private var font: CGFloat { min(22, max(12, floor(bounds.width / 18)), floor(bounds.height / 12)) }
    private var content: NSRect {
        let top = header.maxY + gap
        return NSRect(x: 0, y: top, width: bounds.width, height: bounds.height - top)
    }
    private let blue = NSColor(0x3557CF, dark: 0xADC4FF)

    init(frame: NSRect, keyboard: Keyboard, defaults: UserDefaults) {
        self.keyboard = keyboard
        library = ShortcutLibrary(defaults: defaults, scope: .vibe)
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { stop() }
        super.viewWillMove(toWindow: newWindow)
    }

    func stop() {
        pad?.reset()
        if mode == .vibe { keyboard?.vibeBar?.dismissPicker(in: self) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !header.isEmpty else { return }
        NSColor.special.withAlphaComponent(0.73).setFill()
        let r = header.height / 2
        NSBezierPath(roundedRect: header, xRadius: r, yRadius: r).fill()
        let n = CGFloat(SplitMode.allCases.count)
        let w = compact ? header.width : header.width / n
        let x = compact ? 0 : CGFloat(SplitMode.allCases.firstIndex(of: mode) ?? 0) * w
        NSColor.face.setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: 0, width: w, height: header.height).insetBy(dx: 3, dy: 3),
                     xRadius: r - 3, yRadius: r - 3).fill()
    }

    @discardableResult
    private func button(_ frame: NSRect, _ title: String, _ help: String, _ style: Tile.Style = .shortcut,
                        _ action: @escaping (Tile) -> Void) -> Tile {
        let b = Tile(frame: frame)
        b.title = title
        b.style = style
        b.size = min(font, frame.height * 0.5)
        b.toolTip = help
        b.setAccessibilityElement(true)
        b.setAccessibilityRole(.button)
        b.setAccessibilityLabel(help)
        b.action = { [weak b] in
            guard let b, b.window?.isVisible == true else { return }
            action(b)
        }
        addSubview(b)
        return b
    }

    private func cell(_ i: Int, in area: NSRect, columns: Int, rows: Int, spacing: CGFloat? = nil) -> NSRect {
        let g = spacing ?? gap
        let dx = (area.width + g) / CGFloat(columns), dy = (area.height + g) / CGFloat(rows)
        let x = CGFloat(i % columns) * dx, y = CGFloat(i / columns) * dy
        return NSRect(x: area.minX + x.rounded(), y: area.minY + y.rounded(),
                      width: (x + dx).rounded() - x.rounded() - g, height: (y + dy).rounded() - y.rounded() - g)
    }

    override func mouseUp(with event: NSEvent) {
        if mode == .blank && bounds.contains(convert(event.locationInWindow, from: nil)) {
            display(.blank, menu: !choosing)
        }
    }

    func display(_ next: SplitMode, menu: Bool = false) {
        stop()
        pad = nil
        subviews = []
        selecting = false
        mode = next
        choosing = menu
        needsDisplay = true
        header = .zero
        if mode == .blank && !menu {
            let width = min(bounds.width, 156)
            let height = min(54, max(44, (bounds.height * 0.16).rounded()))
            let frame = NSRect(x: ((bounds.width - width) / 2).rounded(),
                               y: ((bounds.height - height) / 2).rounded(), width: width, height: height)
            let restore = SplitMode.lastActive(library.defaults)
            let key = button(frame, "显示工具", "显示工具", .normal) { [weak self] _ in
                self?.keyboard?.splitMode = restore
            }
            key.size = min(18, max(12, floor(width / 8)))
            if width >= 105 { key.icon = "rectangle.grid.2x2" }
            key.labelColor = blue
            key.toolTip = "恢复" + restore.title
            key.setAccessibilityHelp(key.toolTip)
            return
        }
        let options = SplitMode.allCases
        if compact && menu {
            for (i, item) in options.enumerated() {
                let key = button(cell(i, in: bounds, columns: 1, rows: 5), item == .vibe ? "Vibe" : item.title,
                                 item.title) { [weak self] _ in self?.keyboard?.splitMode = item }
                key.selected = item == mode
            }
            return
        }
        header = NSRect(x: 0, y: 0, width: bounds.width, height: min(54, max(28, (bounds.height * 0.155).rounded())))
        for (i, item) in (compact ? [mode] : options).enumerated() {
            let rect = cell(i, in: header, columns: compact ? 1 : 5, rows: 1, spacing: 0)
            let b = button(rect, item == .numbers ? "123" : "", compact ? "切换中间区域" : item.title, .tool) { [weak self] _ in
                guard let self else { return }
                if compact { display(mode, menu: true) }
                else { keyboard?.splitMode = item }
            }
            b.icon = [.pointer: "hand.draw", .cursor: "a5.split.cursor",
                      .vibe: "chevron.left.forwardslash.chevron.right", .blank: "xmark"][item] ?? ""
            b.size = min(21, rect.height * 0.4, rect.width * 0.36)
            b.labelColor = item == mode ? blue : .muted
            b.setAccessibilityValue(item == mode)
            if compact { b.title += " ﹀" }
        }
        switch mode {
        case .numbers:
            for (i, label) in ["7","8","9","4","5","6","1","2","3","-","0","."].enumerated() {
                guard let key = KeyLayout.rows.joined().first(where: { $0.label == label }) else { continue }
                let tile = button(cell(i, in: content, columns: 3, rows: 4), label == "-" ? "−" : label, label,
                                  i == 9 || i == 11 ? .special : .normal) { [weak self] _ in
                    self?.keyboard?.sendCenter(Shortcut(key.code, []))
                }
                tile.size = min(32, tile.frame.height * 0.56, tile.frame.width * 0.72)
            }
        case .pointer, .cursor: addPad()
        case .vibe: addVibe()
        case .blank: break
        }
    }

    private func addPad() {
        let cursor = mode == .cursor
        let narrow = bounds.width < 220
        let rows = cursor && narrow ? 2 : 1
        let height = floor(content.height * (rows == 2 ? 0.46 : 0.29))
        let controls = NSRect(x: 0, y: bounds.height - height, width: bounds.width, height: height)
        let region = NSRect(x: 0, y: content.minY, width: bounds.width, height: content.height - height - gap)
        let pad = SplitPad(frame: region, cursor: cursor)
        self.pad = pad
        addSubview(pad)
        pad.allowed = { [weak self] in self?.keyboard?.centerPointerAllowed() == true }
        pad.onMove = { [weak self] code in
            guard let self else { return }
            keyboard?.sendCenter(Shortcut(code, selecting ? .maskShift : []))
        }
        if !cursor {
            for (i, title) in ["左键","右键"].enumerated() {
                button(cell(i, in: controls, columns: 2, rows: 1), title, title) { [weak pad] _ in
                    pad?.click(right: i == 1)
                }
            }
            return
        }
        let commands = [("选择","textformat.abc.dottedunderline",nil), ("复制","doc.on.doc",Shortcut(8)),
                        ("粘贴","doc.on.clipboard",Shortcut(9)), ("撤销","arrow.uturn.backward",Shortcut(6)),
                        ("重做","arrow.uturn.forward",Shortcut(6, [.maskCommand,.maskShift]))]
        for (i, command) in commands.enumerated() {
            let area = cell(i, in: controls, columns: narrow ? 3 : 5, rows: rows)
            let showIcon = area.height >= 48 && area.width > 42
            let b = button(area, command.0, command.0) { [weak self] button in
                guard let self else { return }
                if let shortcut = command.2 {
                    keyboard?.sendCenter(shortcut)
                    selecting = false
                    subviews.compactMap { $0 as? Tile }.first { $0.accessibilityLabel() == "选择" }?.selected = false
                } else {
                    selecting.toggle()
                    button.selected = selecting
                }
                self.pad?.selecting = selecting
            }
            if showIcon || area.width < 40 {
                b.style = .normal
                b.icon = command.1
                b.stackedIcon = showIcon
                if !showIcon { b.title = "" }
            }
            b.size = min(17, font)
            if i == 0 { b.restingColor = .tint; b.labelColor = blue }
        }
    }

    func refreshVibe(showing item: VibeItem?) {
        guard mode == .vibe, !choosing else { return }
        if let item {
            let order = library.vibeItems
            let isKey = item.shortcut != nil
            let perPage = (bounds.width < 200 ? 1 : 2) * (isKey ? 4 : 1)
            let sameType = order.filter { ($0.shortcut != nil) == isKey }
            vibePage = (sameType.firstIndex(of: item) ?? 0) / perPage
        }
        display(.vibe)
    }

    private func addVibe() {
        guard let keyboard else { return }
        let macros = keyboard.textLibrary.macros
        let items = library.vibeItems
        let pinned = items.compactMap { item -> TextMacro? in
            guard case .macro(let id) = item else { return nil }
            return macros.first { $0.id == id }
        }
        var bindings = items.compactMap(\.shortcut)
        let interrupt = Shortcut(8, .maskControl)
        let standard = VibeBar.keys.compactMap { $0.item.shortcut }
        // Preserve the user's customized order. Only the stock single-row
        // presets need rearrangement into the two-row tablet layout.
        if bindings == standard {
            bindings = [Shortcut(53, []), Shortcut(48, []), Shortcut(126, []), interrupt,
                        Shortcut(9), Shortcut(36, .maskShift), Shortcut(125, []), Shortcut(36, [])]
        }
        let visibleMacros = pinned.isEmpty ? Array(macros.prefix(2)) : pinned
        let narrow = bounds.width < 200
        let capacity = narrow ? 4 : 8
        let macroSlots = narrow ? 1 : 2
        let pages = max(1, (bindings.count + capacity - 1) / capacity, (visibleMacros.count + macroSlots - 1) / macroSlots)
        vibePage = min(pages - 1, vibePage)
        let grid = NSRect(x: 0, y: content.minY, width: bounds.width, height: floor((content.height + gap) * 2 / 3) - gap)
        let bottom = NSRect(x: 0, y: grid.maxY + gap, width: bounds.width, height: bounds.maxY - grid.maxY - gap)
        let keyStart = vibePage * capacity < bindings.count ? vibePage * capacity : 0
        for (i, shortcut) in bindings.dropFirst(keyStart).prefix(capacity).enumerated() {
            let info = VibeBar.Key(shortcut, name: library.name(shortcut))
            let label = library.name(shortcut) ?? [interrupt: "中断", Shortcut(36, []): "运行", Shortcut(36, .maskShift): "换行"][shortcut] ?? info.label
            let b = button(cell(i, in: grid, columns: capacity / 2, rows: 2), label, info.help) { [weak self] _ in
                self?.keyboard?.sendCenter(shortcut)
            }
            if shortcut == interrupt || shortcut.code == 36 || shortcut == Shortcut(9) {
                b.hint = shortcut.title
            }
            if shortcut == interrupt {
                b.restingColor = NSColor(0xFCE4E6, dark: 0x5A3546)
                b.labelColor = NSColor(0xB4354C, dark: 0xFFACAC)
            }
            if shortcut == Shortcut(36, []) { b.selected = true }
        }
        let step = min(bottom.height, floor(bounds.width / (pages > 1 ? 4 : 5)), 82)
        let plus = NSRect(x: bounds.width - step, y: bottom.minY, width: step, height: bottom.height)
        button(plus, "＋", "添加到 Vibe Coding", .special) { [weak self] b in
            self?.keyboard?.vibeBar?.togglePicker(from: b)
        }
        var space = plus.minX - gap
        if pages > 1 {
            space -= step + gap
            let rect = NSRect(x: space + gap, y: bottom.minY, width: step, height: bottom.height)
            button(rect, "›", "下一页 · 第 \(vibePage + 1)/\(pages) 页", .special) { [weak self] _ in
                guard let self else { return }
                vibePage = (vibePage + 1) % pages
                display(.vibe)
            }
        }
        let macroArea = NSRect(x: 0, y: bottom.minY, width: space, height: bottom.height)
        let start = vibePage * macroSlots < visibleMacros.count ? vibePage * macroSlots : 0
        let visible = visibleMacros.dropFirst(start).prefix(macroSlots)
        if visible.isEmpty {
            let button = button(macroArea, "添加文本宏", "添加文本宏") { [weak self] _ in
                self?.keyboard?.vibeBar?.editMacro(nil)
            }
            if space < 70 {
                button.style = .normal
                button.icon = "text.badge.plus"
                button.title = ""
            }
        }
        for (i, macro) in visible.enumerated() {
            let id = macro.id
            let b = button(cell(i, in: macroArea, columns: visible.count, rows: 1), macro.name, "输入文本宏「" + macro.name + "」") { [weak self] _ in
                self?.keyboard?.insertVibeMacro(id)
            }
            b.restingColor = .tint
            b.labelColor = blue
        }
    }
}
