import AppKit

extension KeySpec {
    init(_ label: String, _ code: UInt16, _ width: Double = 1) {
        self.init(label: label, shifted: nil, code: code, width: width)
    }
}

final class Keyboard {
    let panel = KeyboardPanel()
    let sender = EventSender()
    var onVisibilityChange: ((Bool) -> Void)?
    var onManualVisibility: (() -> Void)?
    var onOptions: ((NSView) -> Void)?
    var onAccess: (() -> Void)?
    var onInputMenu: ((NSView) -> Void)?
    var onVoice: ((Tile) -> Void)?
    var onStroke: ((Stroke) -> Void)?
    var frame: NSRect { panel.frame }
    private var keys: [(KeySpec, Tile)] = []
    private var language: Tile?
    private var languageID: String?
    private var state = KeyboardState()
    private(set) var recording = false
    private weak var recordHint: Tile?
    private var vibeCapture: ((Shortcut) -> Void)?
    private var hideAfterCapture = false
    private var shortcuts: ShortcutLibrary { ShortcutLibrary(defaults: defaults) }
    private var displayedPermission = false
    private let defaults: UserDefaults
    var width: CGFloat {
        get { CGFloat(defaults.integer(forKey: "width")) }
        set {
            screenWidthPercent = 0
            defaults.set(Int(newValue), forKey: "width")
        }
    }
    var screenWidthPercent: Int {
        get {
            let percent = defaults.integer(forKey: "screenWidthPercent")
            return [80, 100].contains(percent) ? percent : 0
        }
        set { defaults.set(newValue, forKey: "screenWidthPercent") }
    }
    var functions: Bool {
        get { defaults.bool(forKey: "functions") }
        set { defaults.set(newValue, forKey: "functions") }
    }
    var shortcutsVisible: Bool {
        get { defaults.bool(forKey: "shortcutsVisible") }
        set { defaults.set(newValue, forKey: "shortcutsVisible") }
    }
    private var shortcutPage = 0
    let positions: PanelPositions
    let fade: PanelFade
    let highlights: HardwareHighlights
    var smartAvoidance: Bool {
        get { defaults.bool(forKey: "smartAvoidance") }
        set {
            defaults.set(newValue, forKey: "smartAvoidance")
            if !newValue, let screen = panel.screen { place(on: screen) }
        }
    }
    var opacity: CGFloat {
        get { fade.opacity }
        set { fade.opacity = newValue }
    }
    private var dragTimer: Timer?
    var onDragStart: (() -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: ["width": 920, "smartAvoidance": true])
        positions = PanelPositions(defaults: defaults)
        fade = PanelFade(panel: panel, defaults: defaults)
        highlights = HardwareHighlights(panel: panel, fade: fade, defaults: defaults)
        positions.importLegacyPosition()
        onStroke = { [weak self] stroke in self?.sender.send(stroke) }
        panel.surface.onDragStart = { [weak self] in self?.beginDrag() }
    }

    private func beginDrag() {
        onDragStart?()
        let start = frame.origin
        let startAreaSize = panel.screen?.visibleFrame.size
        dragTimer?.invalidate()
        // AppKit may hand control back before the window server has finished the drag.
        dragTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
            guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
            timer.invalidate()
            guard let self, self.panel.isVisible, self.frame.origin != start,
                  let screen = self.panel.screen else { return }
            if self.screenWidthPercent != 0 && screen.visibleFrame.size != startAreaSize {
                self.layout(permission: self.displayedPermission, screenFrame: screen.visibleFrame)
            }
            let fit = Placement.clamped(self.frame, in: screen.visibleFrame)
            self.panel.setFrameOrigin(fit.origin)
            self.positions.remember(fit, on: screen)
            self.fade.refresh()
        }
    }

    func hide() {
        onManualVisibility?()
        state = KeyboardState()
        recording = false
        vibeCapture = nil
        hideAfterCapture = false
        dragTimer?.invalidate()
        panel.orderOut(nil)
        highlights.sync()
        onVisibilityChange?(false)
        fade.refresh()
    }

    func show(centered: Bool = false) {
        onManualVisibility?()
        let screen = (panel.isVisible || centered ? panel.screen : positions.lastScreen) ?? NSScreen.main
        layout(centered: true, screenFrame: screen?.visibleFrame)
        if let screen {
            if centered { positions.remember(frame, on: screen) }
            else { place(on: screen) }
        }
        panel.orderFrontRegardless()
        highlights.sync()
        onVisibilityChange?(true)
        fade.refresh()
    }

    func place(on screen: NSScreen, avoiding bounds: CGRect? = nil, click: CGPoint? = nil) {
        let area = screen.visibleFrame
        let home = positions.preferred(size: frame.size, area: area, id: PanelPositions.identifier(screen))
        var next = home
        if smartAvoidance {
            if let bounds, bounds.intersects(area) {
                next = Placement.avoiding(bounds, preferred: home, in: area)
            }
            // A large document can occupy the entire screen. Protect the actual click first.
            if let click, bounds == nil || next.insetBy(dx: -12, dy: -12).contains(click) {
                let target = CGRect(x: click.x - 8, y: click.y - 16, width: 16, height: 32)
                next = Placement.avoiding(target, preferred: home, in: area)
            }
        }
        if frame.origin != next.origin { panel.setFrameOrigin(next.origin) }
    }

    func showAutomatically(near point: NSPoint, bounds: CGRect? = nil) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main else { return }
        if !panel.isVisible || panel.screen != screen {
            layout(centered: true, screenFrame: screen.visibleFrame)
        }
        place(on: screen, avoiding: bounds, click: point)
        if !panel.isVisible {
            panel.orderFrontRegardless()
            highlights.sync()
            onVisibilityChange?(true)
        }
        fade.refresh()
    }

    func refresh() {
        guard panel.isVisible else { return }
        if displayedPermission != sender.permitted { layout() }
        if InputMethod.current?.id != languageID { updateLanguage() }
    }

    private func updateLanguage() {
        let method = InputMethod.current
        languageID = method?.id
        language?.title = method?.abbreviation ?? "中/英"
        language?.toolTip = "当前输入法：" + (method?.name ?? "未知") + "。点按切换中英文"
    }

    static let bottom: [KeySpec] = [
        KeySpec("", 1000, 1.4), KeySpec("⌃ ctrl", 59, 1.35), KeySpec("⌥ opt", 58, 1.45),
        KeySpec("⌘ cmd", 55, 1.55), KeySpec("空格", 49, 5.25),
        KeySpec("←", 123), KeySpec("↑", 126), KeySpec("↓", 125), KeySpec("→", 124)
    ]

    @discardableResult
    private func tile(_ rect: NSRect, _ title: String, _ style: Tile.Style, _ size: CGFloat,
                      icon: String = "", help: String = "", action: @escaping (Tile) -> Void) -> Tile {
        let button = Tile(frame: rect)
        button.style = style
        button.title = title
        button.size = size
        button.icon = icon
        button.setAccessibilityElement(true)
        button.setAccessibilityRole(.button)
        button.setAccessibilityLabel(help.isEmpty ? title : help)
        if !help.isEmpty { button.toolTip = help }
        button.action = { [weak button] in if let button { action(button) } }
        panel.contentView?.addSubview(button)
        return button
    }

    func layout(centered: Bool = false, permission: Bool? = nil, screenFrame: NSRect? = nil) {
        let area = screenFrame ?? (centered ? NSScreen.main : panel.screen)?.visibleFrame
            ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        displayedPermission = permission ?? sender.permitted
        let banner: CGFloat = displayedPermission ? 0 : 42
        let percent = screenWidthPercent
        let adaptive = percent != 0
        let requested = adaptive ? max(640, (area.width * CGFloat(percent) / 100).rounded()) : width
        let w = min(requested, area.width - 16)
        // Limit height on ultrawide desktops without shrinking below the old XL preset.
        let maxScale = adaptive ? max(1200 / 920.0, area.height / 640) : 1.32
        let scale = min(w / 920, maxScale)
        let toolScale = adaptive ? max(1, scale) : 1
        let top = (48 * toolScale).rounded()
        let gap = ((adaptive ? 4 : 6) * scale).rounded()
        let pad = ((adaptive ? 8 : 12) * scale).rounded()
        let available = area.height - pad - top - banner - 16
        let showShortcuts = shortcutsVisible && vibeCapture == nil
        let functions = self.functions || vibeCapture != nil
        let desiredRow = (58 * scale).rounded()
        let extra: CGFloat = showShortcuts ? min(max(52, desiredRow), floor(available / 6)) : 0
        let rowHeight = min(desiredRow, floor((available - extra) / (functions ? 5.76 : 5)))
        let fnHeight: CGFloat = functions ? (rowHeight * 0.76).rounded() : 0
        let h = top + banner + fnHeight + extra + rowHeight * 5 + pad - gap
        let x = (centered ? area.midX : frame.midX) - w / 2
        let y = centered ? area.minY + 18 : frame.minY
        let origin = NSPoint(x: max(area.minX, min(x, area.maxX - w)).rounded(), y: max(area.minY, min(y, area.maxY - h)).rounded())
        panel.setFrame(NSRect(origin: origin, size: NSSize(width: w, height: h)), display: false)
        panel.contentView?.subviews = []
        keys.removeAll()
        state.clear()
        panel.surface.dragHeight = top
        let toolbarWidth = toolScale > 1 ? max(920, w / toolScale) : w
        toolbar(width: toolbarWidth, pad: pad / toolScale, scale: toolScale)
        if !displayedPermission {
            let message = w < 700 ? "需要辅助功能权限 · 点此授权" : "点此授权辅助功能    ·    已授权但仍显示此提示时，请退出并重新打开 A5 OSK ↗"
            tile(NSRect(x: pad, y: top, width: w - pad * 2, height: 34), message, .banner, 13,
                 icon: "lock.shield") { [weak self] _ in self?.onAccess?() }
        }
        var cursor = top + banner
        var rows = KeyLayout.rows + [Self.bottom]
        if functions { rows.insert(KeyLayout.functionRow, at: 0) }
        let unit = (w - pad * 2 + gap) / 15
        for (index, row) in rows.enumerated() {
            let small = functions && index == 0
            if showShortcuts && index == (functions ? 1 : 0) {
                shortcutRow(in: NSRect(x: pad, y: cursor, width: w - 2 * pad, height: extra - gap), gap: gap, scale: toolScale)
                cursor += extra
            }
            let step = small ? fnHeight : rowHeight
            var left = pad
            for spec in row {
                let next = left + spec.width * unit
                let rect = NSRect(x: left.rounded(), y: cursor, width: next.rounded() - left.rounded() - gap, height: step - gap)
                let code = spec.code
                let style: Tile.Style = code == 36 ? .primary : (spec.shifted != nil || code == 49 ? .normal : .special)
                let size: CGFloat = small || [55,58,59,49,1000].contains(code) ? 14 : (spec.shifted == nil ? 20 : 19)
                let help = [1000:"切换中英文", 57:"锁定大写", 56:"Shift", 60:"Shift", 51:"退格", 36:"回车", 48:"Tab"][Int(code)] ?? ""
                let button = tile(rect, spec.label, style, max(11, size * scale), help: help) { [weak self] view in
                    self?.press(spec, view: view)
                }
                if code == 1000 { language = button; button.icon = "globe" }
                if !recording && [51,123,124,125,126].contains(code) {
                    button.repeatAction = { [weak self] in self?.repeatStroke() }
                }
                keys.append((spec, button))
                left = next
            }
            cursor += step
        }
        updateLanguage()
        paint()
        highlights.bind(keys)
        panel.invalidateShadow()
        panel.contentView?.needsDisplay = true
    }

    private func toolbar(width w: CGFloat, pad: CGFloat, scale: CGFloat) {
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        @discardableResult
        func tile(_ rect: NSRect, _ title: String, _ style: Tile.Style, _ size: CGFloat,
                  icon: String = "", help: String = "", action: @escaping (Tile) -> Void) -> Tile {
            self.tile(rect.applying(transform), title, style, size * scale, icon: icon, help: help, action: action)
        }
        let stride: CGFloat = w < 700 ? 37 : 43
        if recording {
            if vibeCapture != nil {
                recordHint = tile(NSRect(x: pad, y: 7, width: w - 2 * pad - 70, height: 34),
                                  "添加到 Vibe Coding  ·  选好单键或组合键后填写名称", .banner, 14) { _ in }
            } else {
                tile(NSRect(x: pad, y: 7, width: w - 2 * pad - 116, height: 34),
                     "添加快捷键  ·  点按修饰键和主键后填写名称", .tool, 14) { _ in }
                tile(NSRect(x: w - pad - 110, y: 7, width: 46, height: 34), "Fn", .tool, 14) { [weak self] _ in
                    guard let self else { return }
                    functions.toggle()
                    layout()
                }
            }
            tile(NSRect(x: w - pad - 62, y: 7, width: 62, height: 34), "取消", .tool, 14) { [weak self] _ in
                self?.setRecording(false)
            }
            return
        }
        let tools: [(String, String, UInt16)] = [
            ("arrow.uturn.backward", "撤销", 6), ("selection.pin.in.out", "全选", 0),
            ("scissors", "剪切", 7), ("doc.on.doc", "拷贝", 8), ("clipboard", "粘贴", 9)
        ]
        let named = w >= 780
        let shortcutWidth: CGFloat = w >= 920 ? 80 : 38
        let toolWidth = named ? min(68, floor((w / 2 - pad - 38 - shortcutWidth) / 5)) : stride
        for (i, item) in tools.enumerated() {
            tile(NSRect(x: pad + CGFloat(i) * toolWidth, y: 7, width: toolWidth - 2, height: 34),
                 named ? item.1 : "", .tool, named ? 13 : 15,
                 icon: item.0, help: item.1) { [weak self] _ in
                guard let self else { return }
                state.clear()
                paint()
                send(Stroke(code: item.2, flags: .maskCommand))
            }
        }
        tile(NSRect(x: pad + toolWidth * 5, y: 7, width: shortcutWidth - 2, height: 34),
             w >= 920 ? "快捷键" : "", .tool, 13, icon: "command", help: "展开或收起快捷键行") { [weak self] _ in
            guard let self else { return }
            shortcutsVisible.toggle()
            shortcutPage = 0
            layout(permission: displayedPermission)
        }.selected = shortcutsVisible
        let grip = Handle(frame: NSRect(x: w / 2 - 29, y: 22, width: 58, height: 5).applying(transform))
        grip.wantsLayer = true
        grip.layer?.backgroundColor = NSColor.systemGray.withAlphaComponent(0.55).cgColor
        grip.layer?.cornerRadius = 2.5 * scale
        grip.toolTip = "拖动键盘"
        panel.contentView?.addSubview(grip)
        func control(_ index: Int, _ name: String, _ icon: String, _ tip: String, action: @escaping (Tile) -> Void) -> Tile {
            tile(NSRect(x: w - pad - stride * CGFloat(index), y: 7, width: stride - 2, height: 34), name, .tool,
                 name.isEmpty ? 16 : 14, icon: icon, help: tip, action: action)
        }
        _ = control(1, "", "keyboard.chevron.compact.down", "隐藏键盘 · 点菜单栏键盘图标恢复") { [weak self] _ in self?.hide() }
        _ = control(2, "", "gearshape", "设置") { [weak self] in self?.onOptions?($0) }
        _ = control(3, "", "character.bubble", "选择输入法") { [weak self] in self?.onInputMenu?($0) }
        control(4, "Fn", "", "显示或隐藏功能键") { [weak self] _ in
            guard let self else { return }
            functions.toggle()
            layout()
        }.selected = functions
        _ = control(5, "esc", "", "退出键") { [weak self] view in self?.press(KeyLayout.functionRow[0], view: view) }
        let voiceWidth: CGFloat = named ? 100 : stride
        tile(NSRect(x: w - pad - stride * 5 - voiceWidth, y: 7, width: voiceWidth - 3, height: 34),
             named ? "豆包语音" : "", .banner, named ? 13 : 16, icon: "mic.fill",
             help: "豆包语音 · 点一下开始，再点一下结束（右 Option）") { [weak self] button in
            guard let self else { return }
            state.clear()
            paint()
            guard displayedPermission else { onAccess?(); return }
            onVoice?(button)
        }
    }

    func chooseVibeKey(_ updated: @escaping (Shortcut) -> Void) {
        guard !recording, !ShortcutNameEditor.shared.isVisible else { return }
        hideAfterCapture = !panel.isVisible
        vibeCapture = updated
        if hideAfterCapture { show() }
        setRecording(true)
    }

    func setRecording(_ enabled: Bool) {
        if enabled && ShortcutNameEditor.shared.isVisible { return }
        recording = enabled
        state = KeyboardState()
        held = nil
        if !enabled {
            vibeCapture = nil
            if hideAfterCapture { hide(); return }
        }
        layout(permission: displayedPermission)
    }

    private func shortcutRow(in rect: NSRect, gap: CGFloat, scale: CGFloat) {
        if recording {
            recordHint = tile(rect, "请选择 ⌘、⌥、⌃ 或 ⇧，再点主键", .banner, 16 * scale) { _ in }
            return
        }

        let items = shortcuts.buttons
        let controlWidth = min(60 * scale, max(44, rect.height))
        let space = rect.width - controlWidth - gap
        let paging = space + gap < CGFloat(items.count) * (70 + gap)
        let available = paging ? space - 2 * (controlWidth + gap) : space
        let capacity = max(1, Int((available + gap) / (70 + gap)))
        let pages = max(1, (items.count + capacity - 1) / capacity)
        shortcutPage = min(shortcutPage, pages - 1)
        let slice = items.dropFirst(shortcutPage * capacity).prefix(capacity)
        let unit = (available + gap) / CGFloat(paging ? capacity : max(1, slice.count))
        let font = min(18 * scale, max(14, (rect.height * 0.30).rounded()))
        for (index, item) in slice.enumerated() {
            let start = (CGFloat(index) * unit).rounded()
            let end = (CGFloat(index + 1) * unit).rounded()
            let frame = NSRect(x: rect.minX + start, y: rect.minY, width: end - start - gap, height: rect.height)
            let help = item.label + (item.hint.isEmpty ? "" : "  " + item.hint) + " · 拖动排序，右键重命名或删除"
            let key = tile(frame, item.label, .shortcut, font, help: help) { [weak self] _ in
                guard let self else { return }
                state.clear()
                paint()
                send(item.shortcut.stroke)
            }
            key.hint = item.hint
            key.menu = shortcuts.menu(for: item.shortcut) { [weak self] in
                guard let self else { return }
                layout(permission: displayedPermission)
            }

            let pageStart = shortcutPage * capacity
            var ghost: Tile?
            key.onReorder = { [weak self, weak key] point, finished in
                guard let self, let key else { return }
                let local = min(slice.count - 1, max(0, Int(floor((point.x - rect.minX) / unit))))
                var destination = pageStart + local
                let overRow = rect.insetBy(dx: -gap, dy: -12).contains(point)
                let arrow = self.panel.surface.subviews.compactMap { $0 as? Tile }.first {
                    ($0.icon == "chevron.left" || $0.icon == "chevron.right") && $0.frame.contains(point)
                }
                if let arrow {
                    destination = arrow.icon == "chevron.left" ? (pageStart + items.count - 1) % items.count
                        : (pageStart + capacity < items.count ? pageStart + capacity : 0)
                }
                let valid = overRow && (point.x < rect.minX + available + gap || arrow != nil)
                if finished {
                    if valid {
                        shortcuts.move(item.shortcut, to: destination)
                        shortcutPage = destination / capacity
                    }
                    layout(permission: displayedPermission)
                    return
                }

                if ghost == nil {
                    self.onDragStart?()
                    let copy = Tile(frame: frame)
                    copy.style = .shortcut
                    copy.title = key.title
                    copy.hint = key.hint
                    copy.size = font
                    copy.selected = true
                    key.alphaValue = 0.2
                    self.panel.surface.addSubview(copy)
                    ghost = copy
                }
                ghost?.alphaValue = valid ? 0.95 : 0.4
                ghost?.setFrameOrigin(NSPoint(x: point.x - frame.width / 2, y: frame.minY))
                var slot = 0
                for case let button as Tile in self.panel.surface.subviews where button !== ghost {
                    if button.icon == "chevron.left" || button.icon == "chevron.right" {
                        button.selected = button === arrow
                    }
                    guard button.style == .shortcut else { continue }
                    defer { slot += 1 }
                    guard button !== key else { continue }
                    let target = valid && arrow == nil ? local : index
                    var next = slot
                    if slot < index && slot >= target { next += 1 }
                    if slot > index && slot <= target { next -= 1 }
                    button.setFrameOrigin(NSPoint(x: rect.minX + (CGFloat(next) * unit).rounded(), y: rect.minY))
                }
            }
        }

        if items.isEmpty {
            tile(NSRect(x: rect.minX, y: rect.minY, width: space, height: rect.height),
                 "恢复预设快捷键", .special, font, icon: "arrow.counterclockwise") { [weak self] _ in
                self?.restorePresets()
            }
        }

        func control(_ index: Int, _ icon: String, _ help: String, action: @escaping () -> Void) {
            let x = rect.maxX - controlWidth - CGFloat(index) * (controlWidth + gap)
            let button = tile(NSRect(x: x, y: rect.minY, width: controlWidth, height: rect.height),
                 "", .special, 17 * scale, icon: icon, help: help) { _ in action() }
            if icon == "plus", let restore = restoreMenu() {
                button.menu = restore
                button.toolTip = "添加快捷键 · 右键恢复已删预设"
            }
        }
        if paging {
            for (index, change, icon, name) in [(2, -1, "chevron.left", "上一页"), (1, 1, "chevron.right", "下一页")] {
                control(index, icon, name + " · 第 \(shortcutPage + 1)/\(pages) 页") { [weak self] in
                    guard let self else { return }
                    shortcutPage = (shortcutPage + change + pages) % pages
                    layout(permission: displayedPermission)
                }
            }
        }
        control(0, "plus", "添加快捷键") { [weak self] in self?.setRecording(true) }
    }

    var missingPresets: [(String, Shortcut)] { shortcuts.missingPresets }

    func restoreMenu() -> NSMenu? {
        let missing = missingPresets
        guard !missing.isEmpty else { return nil }
        let menu = NSMenu()
        for (title, item) in missing {
            menu.addItem(StatusMenu.Command(title + "   " + item.title, icon: "plus") { [weak self] in
                self?.restorePresets(item)
            })
        }
        if missing.count > 1 {
            menu.addItem(.separator())
            menu.addItem(StatusMenu.Command("恢复全部已删预设", icon: "arrow.counterclockwise") { [weak self] in
                self?.restorePresets()
            })
        }
        return menu
    }

    func restorePresets(_ item: Shortcut? = nil) {
        if let item { shortcuts.restore(item) }
        else { for (_, missing) in missingPresets { shortcuts.restore(missing) } }
        shortcutPage = Int.max
        if panel.isVisible && shortcutsVisible { layout(permission: displayedPermission) }
    }

    private func capture(_ key: KeySpec) {
        if KeyboardState.modifiers[key.code] != nil {
            _ = state.press(key)
            let prefix = vibeCapture == nil ? "" : "Vibe Coding  ·  "
            recordHint?.title = prefix + (state.pending.isEmpty ? "请选择按键" :
                "已选 " + Shortcut.symbols(state.pending) + "    ·    继续点修饰键，或点主键命名")
            paint()
            return
        }
        let item = Shortcut(key.code, state.pending)
        let vibeUpdated = vibeCapture
        guard vibeUpdated == nil ? item.valid : item.validKey else {
            recordHint?.title = vibeUpdated == nil ? "请先选择 ⌘、⌥、⌃ 或 ⇧，再点一个主键"
                : "Vibe Coding  ·  请选择普通按键、方向键或功能键"
            return
        }
        // Leave capture mode so the same keyboard can type the optional name.
        let temporary = hideAfterCapture
        hideAfterCapture = false
        setRecording(false)
        let library = vibeUpdated == nil ? shortcuts : ShortcutLibrary(defaults: defaults, scope: .vibe)
        ShortcutNameEditor.shared.edit(item: item, library: library, adding: true, onClose: { [weak self] in
            if temporary { self?.hide() }
        }) { [weak self] in
            if let vibeUpdated { vibeUpdated(item); return }
            guard let self else { return }
            if shortcuts.ordered.first == item { shortcutPage = 0 }
            layout(permission: displayedPermission)
        }
    }

    private func paint() {
        for (spec, button) in keys where spec.code != 1000 {
            button.selected = state.active(spec.code)
            if let alt = spec.shifted {
                let shift = state.shifted(spec)
                button.title = shift ? alt : spec.label
                button.hint = spec.label.first?.isLetter == true ? "" : (shift ? "" : alt)
                button.setAccessibilityLabel(button.title)
            }
        }
    }

    private var held: Stroke?
    private var destination: pid_t?
    private func press(_ key: KeySpec, view: Tile) {
        if recording { capture(key); return }
        held = nil
        if key.code == 1000 {
            state.clear()
            if !InputMethod.toggle() { onInputMenu?(view) }
            updateLanguage()
        } else if let stroke = state.press(key) {
            if view.repeatAction != nil && stroke.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty {
                held = stroke
                destination = NSWorkspace.shared.frontmostApplication?.processIdentifier
            }
            send(stroke)
        }
        paint()
    }

    private func send(_ stroke: Stroke) {
        guard displayedPermission else { onAccess?(); return }
        onStroke?(stroke)
    }

    private func repeatStroke() {
        guard displayedPermission, var stroke = held,
              destination == NSWorkspace.shared.frontmostApplication?.processIdentifier else { held = nil; return }
        stroke.repeating = true
        send(stroke)
    }
}
