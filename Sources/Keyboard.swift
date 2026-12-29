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
    let textLibrary: TextLibrary
    var onInsert: (String) -> Bool = TextInsertion.insert
    private lazy var macroEditor = MacroEditor()
    private weak var shelf: TextShelf?
    private weak var holdPicker: HoldPicker?
    var selectInputSource: (String) -> Bool = { id in
        InputMethod.available.first(where: { $0.id == id })?.select() == true
    }
    weak var vibeBar: VibeBar?
    private(set) weak var center: SplitCenter?
    var splitMode: SplitMode {
        get { SplitMode.load(defaults) }
        set {
            newValue.save(defaults)
            center?.display(newValue)
        }
    }
    private var tabletPage = TabletPage.letters
    var tabletSplit: Bool {
        get { defaults.bool(forKey: "tabletSplit") }
        set {
            tabletPage = .letters
            setTypingPreference(newValue, "tabletSplit")
        }
    }
    private var usesTablet: Bool { splitPercent > 0 && tabletSplit && !recording }

    var splitPercent: Int {
        get { [14, 22, 30].first { $0 == defaults.integer(forKey: "splitPercent") } ?? 0 }
        set {
            tabletPage = .letters
            setTypingPreference(newValue, "splitPercent")
        }
    }
    var cursorPadEnabled: Bool {
        get { defaults.bool(forKey: "cursorPad") }
        set { setTypingPreference(newValue, "cursorPad") }
    }
    var symbolHoldEnabled: Bool {
        get { defaults.bool(forKey: "symbolHold") }
        set { setTypingPreference(newValue, "symbolHold") }
    }
    private func setTypingPreference(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        if panel.isVisible { layout(permission: displayedPermission) }
    }

    private let pinyin = PinyinSync()
    private var candidateFrame = NSRect.zero
    private var candidateScroll = PinyinScroll()
    private var candidateButtons: [Tile] = []
    private var coveredButtons: [NSView] = []
    var syncCandidates: Bool {
        get { defaults.bool(forKey: "syncPinyinCandidates") }
        set {
            defaults.set(newValue, forKey: "syncPinyinCandidates")
            updateCandidateSync()
        }
    }

    private func updateCandidateSync() {
        pinyin.setActive(panel.isVisible && syncCandidates && displayedPermission && !recording && shelf == nil && holdPicker == nil)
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
    private var input: Placement.Input?
    private var dragTimer: Timer?
    private weak var settingsButton: Tile?
    var updateAvailable = false {
        didSet { updateGear() }
    }

    private func updateGear() {
        settingsButton?.showsBadge = updateAvailable
        settingsButton?.toolTip = updateAvailable ? "设置 · 有新版本" : "设置"
        settingsButton?.setAccessibilityLabel(settingsButton?.toolTip)
    }

    private weak var pinButton: Tile?
    private weak var dragHandle: Handle?
    var dragLocked: Bool {
        get { panel.surface.dragLocked }
        set {
            defaults.set(newValue, forKey: "keyboardDragLocked")
            panel.surface.dragLocked = newValue
            updatePin()
        }
    }
    private func updatePin() {
        guard let button = pinButton else { return }
        button.selected = dragLocked
        button.icon = dragLocked ? "pin.fill" : "pin"
        if !button.title.isEmpty { button.title = dragLocked ? "已固定" : "固定" }
        button.toolTip = dragLocked ? "取消固定，允许拖动键盘" : "固定键盘位置，禁止拖动"
        button.setAccessibilityLabel(button.toolTip)
        button.setAccessibilityValue(dragLocked)
        dragHandle?.alphaValue = dragLocked ? 0.25 : 1
        dragHandle?.toolTip = dragLocked ? "已固定，点图钉解除" : "拖动键盘"
    }
    var onDragStart: (() -> Void)?

    init(defaults: UserDefaults = .standard, pasteboard: @escaping () -> NSPasteboard = { .general }) {
        self.defaults = defaults
        textLibrary = TextLibrary(defaults: defaults, pasteboard: pasteboard)
        defaults.register(defaults: ["cursorPad": true, "symbolHold": true, "tabletSplit": true])
        defaults.register(defaults: ["width": 920, "smartAvoidance": true, "syncPinyinCandidates": true])
        positions = PanelPositions(defaults: defaults)
        fade = PanelFade(panel: panel, defaults: defaults)
        highlights = HardwareHighlights(panel: panel, fade: fade, defaults: defaults)
        pinyin.onChange = { [weak self] in
            guard let self else { return }
            displayCandidates(pinyin.items, selectedIndex: pinyin.selectedIndex)
        }
        textLibrary.onChange = { [weak self] in self?.shelf?.refresh() }
        positions.importLegacyPosition()
        panel.surface.dragLocked = defaults.bool(forKey: "keyboardDragLocked")
        onStroke = { [weak self] stroke in
            guard let self else { return }
            sender.send(stroke)
            if !stroke.repeating && stroke.flags.intersection([.maskControl, .maskCommand]).isEmpty {
                refreshRemotePointer()
            }
        }
        panel.surface.onDragStart = { [weak self] in self?.beginDrag() }
    }

    private func refreshRemotePointer() {
        guard let tap = NSApp.currentEvent, tap.window === panel, tap.type == .leftMouseUp,
              let point = tap.cgEvent?.location,
              let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let refresh = SplitPointerRefresh(split: splitPercent > 0, event: tap, position: point, target: pid)
        else { return }
        // Let the destination handle keyDown before refreshing the cursor.
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(35)) { [weak self] in
            guard let self, panel.isVisible, splitPercent > 0,
                  NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == panel.windowNumber
            else { return }
            sender.refreshPointer(refresh)
        }
    }

    private func beginDrag() {
        onDragStart?()
        input = nil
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
        tabletPage = .letters
        recording = false
        vibeCapture = nil
        hideAfterCapture = false
        dragTimer?.invalidate()
        dismissOverlays()
        center?.stop()
        panel.orderOut(nil)
        highlights.sync()
        updateCandidateSync()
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
        updateCandidateSync()
        onVisibilityChange?(true)
        fade.refresh()
    }

    func place(on screen: NSScreen, avoiding bounds: CGRect? = nil, click: CGPoint? = nil) {
        input = smartAvoidance ? Placement.Input(bounds: bounds, click: click, in: screen.visibleFrame) : nil
        layout(permission: displayedPermission, screenFrame: screen.visibleFrame, reposition: screen)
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
            updateCandidateSync()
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
        language?.toolTip = "当前输入法：" + (method?.name ?? "未知") + "。轻点切换中英文，长按选择输入法"
        language?.setAccessibilityHelp(language?.toolTip)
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

    func layout(centered: Bool = false, permission: Bool? = nil, screenFrame: NSRect? = nil,
                reposition: NSScreen? = nil) {
        if centered { input = nil }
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
        let showShortcuts = shortcutsVisible && vibeCapture == nil
        let functions = self.functions || vibeCapture != nil
        let tablet = usesTablet
        let normalScale = min(w / 920, maxScale)
        func rows(limit: CGFloat? = nil) -> KeyboardRows {
            KeyboardRows(scale: normalScale, adaptive: adaptive, functions: functions, tablet: tablet,
                         shortcuts: showShortcuts, banner: banner, screenHeight: area.height, limit: limit)
        }
        var metrics = rows()
        var next = NSRect(x: (centered ? area.midX : frame.midX) - w / 2,
                          y: centered ? area.minY + 18 : frame.minY, width: w, height: metrics.height)
        if let screen = reposition ?? (input == nil ? nil : panel.screen) {
            let id = PanelPositions.identifier(screen)
            next = positions.preferred(size: next.size, area: area, id: id)
            if let input {
                let plan = input.plan(preferred: next, in: area)
                if plan.height < metrics.height {
                    metrics = rows(limit: plan.height)
                    next = positions.preferred(size: CGSize(width: w, height: metrics.height), area: area, id: id)
                }
                next = Placement.avoiding(plan.target, preferred: next, in: area)
            }
        } else {
            next = Placement.clamped(next, in: area)
        }
        // A normal focus change should not recreate keys or clear modifiers.
        if reposition != nil && frame.size == next.size {
            if frame.origin != next.origin { panel.setFrameOrigin(next.origin) }
            return
        }
        panel.setFrame(next, display: false)
        let scale = metrics.scale, toolScale = metrics.toolScale, top = metrics.top
        let gap = metrics.gap, pad = metrics.pad, rowHeight = metrics.row
        let extra = metrics.extra, fnHeight = metrics.fn
        dismissOverlays()
        coveredButtons.removeAll()
        candidateButtons.removeAll()
        center = nil
        panel.contentView?.subviews = []
        keys.removeAll()
        language = nil
        state.clear()
        panel.surface.dragHeight = top
        let toolbarWidth = toolScale > 1 ? max(920, w / toolScale) : w
        toolbar(width: toolbarWidth, pad: pad / toolScale, scale: toolScale)
        // Without shortcuts, borrow the toolbar up to the settings and hide buttons.
        let inset = (4 * toolScale).rounded()
        candidateFrame = NSRect(x: pad, y: inset, width: (settingsButton?.frame.minX ?? w - pad) - pad - gap,
                                height: top - 2 * inset)
        if !displayedPermission {
            let message = w < 700 ? "需要辅助功能权限 · 点此授权" : "点此授权辅助功能    ·    已授权但仍显示此提示时，请退出并重新打开 A5 OSK ↗"
            tile(NSRect(x: pad, y: top, width: w - pad * 2, height: 34), message, .banner, 13,
                 icon: "lock.shield") { [weak self] _ in self?.onAccess?() }
        }
        var cursor = top + banner
        let split = splitPercent
        let cut = split > 0 ? (w * CGFloat(split) / 100).rounded() : 0
        func addRow(_ row: [KeySpec], index: Int, height: CGFloat) {
            let frames = metrics.keyFrames(row: row, index: index, y: cursor, step: height, width: w, cut: cut)
            for (spec, rect) in zip(row, frames) {
                addKey(spec, rect: rect, scale: scale, small: index < 0, split: split > 0, tablet: false)
            }
            cursor += height
        }
        if functions { addRow(KeyLayout.functionRow, index: -1, height: fnHeight) }
        if showShortcuts {
            candidateFrame = NSRect(x: pad, y: cursor, width: w - 2 * pad, height: extra - gap)
            shortcutRow(in: candidateFrame, gap: gap, scale: toolScale)
            cursor += extra
        }
        var centerTop = cursor
        if tablet {
            let buttons = tabletPage.buttons(width: w, pad: pad, gap: gap, cut: cut, top: cursor, step: rowHeight)
            for (action, rect) in buttons {
                switch action {
                case .key(let spec):
                    addKey(spec, rect: rect, scale: scale, small: false, split: true, tablet: true)
                case .page(let page, let title):
                    tile(rect, title, page == .letters ? .primary : .special, max(12, 16 * scale)) { [weak self] _ in
                        guard let self else { return }
                        tabletPage = page
                        layout(permission: displayedPermission)
                    }
                case .symbol(let symbol, let quick):
                    if quick { centerTop = rect.maxY + gap }
                    tile(rect, symbol, quick ? .tool : .normal, max(14, (quick ? 17 : 22) * scale)) { [weak self] _ in
                        self?.typeSymbol(symbol)
                    }
                }
            }
        } else {
            let rows = split > 0 ? KeyLayout.splitRows : KeyLayout.rows
            for (index, row) in rows.enumerated() { addRow(row, index: index, height: rowHeight) }
            let space = Self.bottom[4]
            let bottom = split > 0 ? [space] + Self.bottom.prefix(4) + Self.bottom.suffix(4) + [space] : Self.bottom
            addRow(bottom, index: 4, height: rowHeight)
        }
        if cut > 0 && !recording {
            let inset = min(gap * 1.5, cut * 0.03).rounded()
            let region = NSRect(x: ((w - cut) / 2).rounded() + inset, y: centerTop,
                                width: cut - inset * 2, height: metrics.height - pad - centerTop)
            if region.width >= 60 && region.height >= 90 {
                let module = SplitCenter(frame: region, keyboard: self, defaults: defaults)
                center = module
                panel.surface.addSubview(module)
                module.display(splitMode)
            }
        }
        updateLanguage()
        paint()
        highlights.bind(keys)
        updateCandidateSync()
        displayCandidates(pinyin.items, selectedIndex: pinyin.selectedIndex)
        panel.invalidateShadow()
        panel.contentView?.needsDisplay = true
    }

    func sendCenter(_ shortcut: Shortcut) {
        guard panel.isVisible, !recording else { return }
        state.clear()
        paint()
        send(shortcut.stroke)
    }

    func centerPointerAllowed() -> Bool {
        guard panel.isVisible, !recording else { return false }
        guard displayedPermission, sender.permitted else { onAccess?(); return false }
        return true
    }

    private func typeSymbol(_ symbol: String) {
        // Use normal key events for the punctuation available on the keyboard.
        // Only dedicated Unicode symbols need the text insertion path.
        if let key = KeyLayout.rows.joined().first(where: { $0.label == symbol || $0.shifted == symbol }) {
            send(Stroke(code: key.code, flags: key.shifted == symbol ? .maskShift : []))
        } else if insertText(symbol) {
            refreshRemotePointer()
        } else {
            NSSound.beep()
        }
    }

    private func addKey(_ spec: KeySpec, rect: NSRect, scale: CGFloat, small: Bool, split: Bool, tablet: Bool) {
        let code = spec.code
        let printable = spec.shifted != nil || code == 49
        let style: Tile.Style = code == 36 ? .primary : (printable ? .normal : .special)
        let size: CGFloat
        if tablet { size = [49, 1000, 36].contains(code) ? 16 : 22 }
        else { size = small || [55,58,59,49,1000].contains(code) ? 14 : (spec.shifted == nil ? 20 : 19) }
        let help = [1000:"切换中英文", 57:"锁定大写", 56:"Shift", 60:"Shift", 51:"退格", 36:"回车", 48:"Tab"][Int(code)] ?? ""
        let button = tile(rect, spec.label, style, max(11, size * scale), help: help) { [weak self] view in
            self?.press(spec, view: view)
        }
        if code == 1000 { language = button; button.icon = "globe" }
        if !recording && [51,123,124,125,126].contains(code) {
            button.repeatAction = { [weak self] in self?.repeatStroke() }
        }
        if !recording { configureGestures(button, spec) }
        if split && [55, 58, 59].contains(code) && rect.width < size * scale * 3.8 {
            button.title = String(spec.label.prefix(1))
        }
        keys.append((spec, button))
    }

    // Only replace the borrowed row. Rebuilding the entire keyboard on each
    // syllable would reset pending keys, interrupt presses and shift the layout.
    func displayCandidates(_ items: [PinyinCandidate], selectedIndex: Int? = 0) {
        candidateButtons.forEach { $0.removeFromSuperview() }
        candidateButtons.removeAll()
        coveredButtons.forEach { $0.isHidden = false }
        coveredButtons.removeAll()
        let frame = candidateFrame
        guard !items.isEmpty, frame.width > 0, frame.height > 0, !recording,
              syncCandidates, panel.isVisible, displayedPermission else { return }

        coveredButtons = panel.surface.subviews.filter { !$0.isHidden && $0.frame.intersects(frame) }
        coveredButtons.forEach { $0.isHidden = true }
        let gap = max(3, (frame.height / 10).rounded())
        let control = min(max(40, frame.height), 56, floor(frame.width / 12))
        let width = (frame.width - 3 * control - gap) / CGFloat(items.count)
        let turn = pinyin.pagingAction()
        for direction in [PinyinDirection.previous, .next] {
            let left = direction == .previous
            let arrow = NSRect(x: left ? frame.minX : frame.maxX - 2 * control, y: frame.minY,
                               width: control, height: frame.height)
            let button = tile(arrow, "", .special, min(19, frame.height * 0.4),
                              icon: left ? "chevron.left" : "chevron.right",
                              help: left ? "候选词上一页" : "候选词下一页") { _ in turn(direction) }
            if !pinyin.canTurn(direction) { button.alphaValue = 0.4 }
            candidateButtons.append(button)
        }
        let font = min(28, max(15, (frame.height * 0.43).rounded()))
        for (index, item) in items.enumerated() {
            let row = NSRect(x: frame.minX + control + gap + (CGFloat(index) * width).rounded(), y: frame.minY,
                             width: floor(width - gap), height: frame.height)
            let choose = pinyin.action(for: item)
            let button = tile(row, item.text, .shortcut, font, help: "选择候选词 " + item.text) { [weak self] _ in
                guard let self else { return }
                state.clear()
                paint()
                choose()
            }
            button.selected = index == selectedIndex
            candidateButtons.append(button)
        }
        let close = NSRect(x: frame.maxX - control, y: frame.minY, width: control, height: frame.height)
        candidateButtons.append(tile(close, "", .tool, font, icon: "xmark", help: "收起本次候选栏") { [weak self] _ in
            self?.pinyin.dismiss()
        })
        for button in candidateButtons {
            button.onSwipe = turn
            button.onScroll = { [weak self] event in
                let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
                if let direction = self?.candidateScroll.update(
                    dx: event.scrollingDeltaX * scale, dy: event.scrollingDeltaY * scale, time: event.timestamp,
                    began: event.phase.contains(.began), phased: !event.phase.isEmpty,
                    momentum: !event.momentumPhase.isEmpty) {
                    turn(direction)
                }
            }
        }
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
        let shortcutWidth: CGFloat = w >= 920 ? 74 : 38
        // Keep the shared clipboard entry labelled even on the smallest keyboard.
        let clipboardWidth: CGFloat = 72
        let toolWidth = min(named ? 68 : stride, floor((w / 2 - pad - 34 - shortcutWidth - clipboardWidth) / 5))
        let toolSize: CGFloat = named ? (toolWidth < 54 ? 12 : 13) : 15
        for (i, item) in tools.enumerated() {
            tile(NSRect(x: pad + CGFloat(i) * toolWidth, y: 7, width: toolWidth - 2, height: 34),
                 named ? item.1 : "", .tool, toolSize,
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
        tile(NSRect(x: pad + toolWidth * 5 + shortcutWidth, y: 7, width: clipboardWidth - 2, height: 34),
             "剪贴板", .tool, 13, icon: "list.clipboard.fill", help: "剪贴板 · 文本宏与剪贴板历史") { [weak self] _ in
            self?.openShelf()
        }
        let grip = Handle(frame: NSRect(x: w / 2 - 29, y: 22, width: 58, height: 5).applying(transform))
        grip.wantsLayer = true
        grip.layer?.backgroundColor = NSColor.systemGray.withAlphaComponent(0.55).cgColor
        grip.layer?.cornerRadius = 2.5 * scale
        dragHandle = grip
        panel.contentView?.addSubview(grip)
        let space = w / 2 - pad - 36
        let pinWidth: CGFloat = w >= 920 ? 80 : 0
        let step = min(46, floor((space - (named ? 100 : 0) - pinWidth) /
                                 (pinWidth > 0 ? 6 : (named ? 7 : 8))))
        var right = w - pad
        @discardableResult
        func control(_ name: String, _ icon: String, _ tip: String, width: CGFloat? = nil,
                     action: @escaping (Tile) -> Void) -> Tile {
            let slot = width ?? step
            right -= slot
            return tile(NSRect(x: right, y: 7, width: slot - 2, height: 34), name, .tool,
                        name.isEmpty ? 16 : (icon.isEmpty ? 14 : 13), icon: icon, help: tip, action: action)
        }
        control("", "keyboard.chevron.compact.down", "隐藏键盘 · 点菜单栏键盘图标恢复") { [weak self] _ in self?.hide() }
        settingsButton = control("", "gearshape", "设置") { [weak self] in self?.onOptions?($0) }
        updateGear()
        control("", "character.bubble", "选择输入法") { [weak self] in self?.onInputMenu?($0) }
        control("Fn", "", "显示或隐藏功能键") { [weak self] _ in
            guard let self else { return }
            functions.toggle()
            layout()
        }.selected = functions
        control("esc", "", "退出键") { [weak self] view in self?.press(KeyLayout.functionRow[0], view: view) }
        let voiceWidth: CGFloat = named ? 100 : step
        right -= voiceWidth
        tile(NSRect(x: right, y: 7, width: voiceWidth - 3, height: 34),
             named ? "豆包语音" : "", .banner, named ? 13 : 16, icon: "mic.fill",
             help: "豆包语音 · 点一下开始，再点一下结束（右 Option）") { [weak self] button in
            guard let self else { return }
            state.clear()
            paint()
            guard displayedPermission else { onAccess?(); return }
            onVoice?(button)
        }
        control("", BottomKeyboardIcon.name, "移到屏幕底部") { [weak self] _ in self?.show(centered: true) }
        pinButton = control(pinWidth > 0 ? "固定" : "", "pin", "固定键盘位置",
                            width: pinWidth > 0 ? pinWidth : step) { [weak self] _ in self?.dragLocked.toggle() }
        updatePin()
    }

    private func dismissOverlays() {
        holdPicker?.removeFromSuperview()
        holdPicker = nil
        shelf?.removeFromSuperview()
        shelf = nil
    }

    private func insertText(_ text: String) -> Bool {
        guard panel.isVisible, !recording else { return false }
        guard displayedPermission else { onAccess?(); return false }
        state.clear()
        paint()
        return onInsert(text)
    }

    func insertVibeMacro(_ id: UUID) {
        guard !recording, let item = textLibrary.macros.first(where: { $0.id == id }) else { return }
        state.clear()
        if panel.isVisible { paint() }
        if !onInsert(item.text) {
            if !sender.permitted { onAccess?() }
            else { NSSound.beep() }
        }
    }

    func editVibeMacro(_ item: TextMacro?, onSave: @escaping (UUID) -> Void) {
        guard !recording else { return }
        macroEditor.edit(item, keyboard: self, onSave: onSave)
    }

    func openShelf() {
        guard panel.isVisible, !recording, shelf == nil, holdPicker == nil else { return }
        center?.stop()
        let view = TextShelf(frame: panel.surface.bounds, library: textLibrary)
        shelf = view
        updateCandidateSync()
        view.onClose = { [weak self] in
            self?.dismissOverlays()
            self?.updateCandidateSync()
        }
        view.onEdit = { [weak self] item in
            guard let self else { return }
            dismissOverlays()
            updateCandidateSync()
            macroEditor.edit(item, keyboard: self)
        }
        view.onInsert = { [weak self] in self?.insertText($0) ?? false }
        panel.surface.addSubview(view)
    }

    private func preparePicker(_ view: HoldPicker) {
        holdPicker = view
        updateCandidateSync()
        view.onDismiss = { [weak self] in
            self?.dismissOverlays()
            self?.updateCandidateSync()
        }
    }

    private func configureGestures(_ button: Tile, _ spec: KeySpec) {
        if spec.code == 1000 {
            button.onHold = { [weak self, weak button] in
                guard let self, let button, !recording, shelf == nil, holdPicker == nil else { return nil }
                let methods = InputMethod.available.map { InputMethodPicker.Option(id: $0.id, name: $0.name) }
                guard !methods.isEmpty else { return nil }
                let view = InputMethodPicker()
                preparePicker(view)
                view.present(over: button, methods: methods, current: InputMethod.current?.id) { [weak self] id in
                    guard let self, panel.isVisible, !recording else { return }
                    state.clear()
                    paint()
                    pinyin.clear()
                    if !selectInputSource(id) { NSSound.beep() }
                    updateLanguage()
                }
                return view
            }
            return
        }
        if spec.code == 49, cursorPadEnabled {
            button.toolTip = "点按空格，按住滑动移动光标，配合 Shift 选字"
            button.onCursorMove = { [weak self, weak button] codes, finished in
                guard let self, panel.isVisible, !recording else { return }
                button?.title = finished ? "空格" : "↔ ↕"
                let flags = state.pending.intersection(.maskShift).union([.maskNumericPad, .maskSecondaryFn])
                if displayedPermission {
                    for code in codes { send(Stroke(code: code, flags: flags)) }
                }
                if finished { state.clear(); paint() }
            }
        }
        guard symbolHoldEnabled, spec.shifted != nil else { return }
        button.toolTip = "长按选择符号"
        button.onHold = { [weak self, weak button] in
            guard let self, let button, !recording, shelf == nil, holdPicker == nil,
                  state.pending.intersection([.maskControl, .maskCommand, .maskAlternate]).isEmpty else { return nil }
            let options = SymbolChoices.options(for: spec.code)
            guard !options.isEmpty else { return nil }
            let view = SymbolPicker()
            preparePicker(view)
            let uppercase = state.shifted(spec) && spec.label.first?.isLetter == true
            view.present(over: button, options: uppercase ? options.map { $0.uppercased() } : options) { [weak self] value in
                if self?.insertText(value) == false { NSSound.beep() }
            }
            return view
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
        let tablet = usesTablet
        for (spec, button) in keys where spec.code != 1000 {
            button.selected = state.active(spec.code)
            if let alt = spec.shifted {
                let shift = state.shifted(spec)
                let letter = spec.label.first?.isLetter == true
                button.title = shift || (tablet && letter) ? alt : spec.label
                button.hint = tablet || letter || shift ? "" : alt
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
            pinyin.clear()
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

// Compute the full and temporarily fitted layouts without resizing the live
// panel twice. A height limit never changes the saved width or scale preset.
private struct KeyboardRows {
    let scale, toolScale, top, gap, pad, extra, row, fn, height: CGFloat

    func keyFrames(row: [KeySpec], index: Int, y: CGFloat, step: CGFloat, width: CGFloat, cut: CGFloat) -> [NSRect] {
        let span = width - 2 * pad + gap
        func rect(_ x: CGFloat, _ pitch: CGFloat) -> NSRect {
            NSRect(x: x, y: y, width: pitch - gap, height: step - gap)
        }
        guard cut > 0 else {
            let unit = span / row.reduce(0) { $0 + $1.width }
            var left = pad
            return row.map { key in
                let start = left.rounded()
                left += key.width * unit
                return rect(start, left.rounded() - start)
            }
        }

        // Build both hands from the outer edge toward the center. Only the
        // innermost column absorbs rounding and spans any unused slots.
        let half = floor((span - cut) / 2)
        let unit = (half / 7).rounded()
        let splitAfter = (row.count + 1) / 2
        return row.indices.map { i in
            let left = i < splitAfter
            let offset = left ? i : row.count - 1 - i
            let count = left ? splitAfter : row.count - splitAfter
            let start: CGFloat
            let pitch: CGFloat
            if index < 0 {
                // The extra Esc key stays on the left. F1…F12 all have the same width.
                pitch = floor(half / 7)
                start = CGFloat(offset) * pitch
            } else {
                // Each outer spacebar spans three columns instead of one.
                let extra = index == 4 ? 2 : 0
                start = offset == 0 ? 0 : CGFloat(offset + extra) * unit
                let end = offset == count - 1 ? half : CGFloat(offset + 1 + extra) * unit
                pitch = end - start
            }
            return rect(left ? pad + start : width - pad + gap - start - pitch, pitch)
        }
    }

    init(scale normal: CGFloat, adaptive: Bool, functions: Bool, tablet: Bool, shortcuts: Bool,
         banner: CGFloat, screenHeight: CGFloat, limit: CGFloat?) {
        let count: CGFloat = tablet ? 4 : 5
        let rowSize: CGFloat = tablet && adaptive ? 54 : 58
        let spacing: CGFloat = adaptive && !tablet ? 4 : 6
        let rows: CGFloat = count + (functions ? 0.76 : 0)
        if let limit {
            let units = 48 + (rows + (shortcuts ? 1 : 0)) * rowSize + spacing
            scale = min(normal, max(0.5, (limit - banner) / units))
        } else {
            scale = normal
        }
        toolScale = adaptive ? max(1, scale) : 1
        top = (48 * toolScale).rounded()
        gap = (spacing * scale).rounded()
        pad = ((adaptive ? 8 : 12) * scale).rounded()
        let available = min(screenHeight - 16, (limit ?? screenHeight) + gap) - pad - top - banner
        let desired = (rowSize * scale).rounded()
        extra = shortcuts ? min(max(52, desired), floor(available / 6)) : 0
        row = min(desired, floor((available - extra) / rows))
        fn = functions ? (row * 0.76).rounded() : 0
        height = top + banner + fn + extra + row * count + pad - gap
    }
}
