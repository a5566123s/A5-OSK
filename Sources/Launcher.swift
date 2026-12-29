import AppKit

// A nonactivating panel keeps the destination app's insertion point intact.
final class LauncherPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    let pill: LauncherPill
    private let defaults: UserDefaults
    private var anchor: CGPoint = .zero
    private var dragOrigin: CGPoint?
    private var isExpanded = false
    static let scaleOptions = [100, 125, 150, 175, 200]
    var scalePercent: Int {
        get {
            let value = defaults.integer(forKey: "launcherScalePercent")
            return Self.scaleOptions.contains(value) ? value : 100
        }
        set {
            guard Self.scaleOptions.contains(newValue) else { return }
            defaults.set(newValue, forKey: "launcherScalePercent")
            resize(expanded: false, immediate: true)
        }
    }
    private var preferredScale: CGFloat { CGFloat(scalePercent) / 100 }
    var voiceEnabled: Bool {
        get { !pill.microphone.isHidden }
        set {
            defaults.set(newValue, forKey: "launcherVoice")
            pill.microphone.isHidden = !newValue
            resize(expanded: false, immediate: true)
        }
    }
    var codingEnabled: Bool {
        get { !pill.coding.isHidden }
        set {
            defaults.set(newValue, forKey: "launcherCoding")
            pill.coding.isHidden = !newValue
            if !newValue { pill.barVisible = false }
            resize(expanded: false, immediate: true)
        }
    }
    private func compactWidth(at scale: CGFloat) -> CGFloat { ceil((98 + pill.accessoryWidth) * scale) }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        pill = LauncherPill(defaults: defaults)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 98, height: 36),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "A5 OSK 悬浮球"
        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        hasShadow = true
        isOpaque = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        defaults.register(defaults: ["launcherVoice": true, "launcherCoding": true])
        pill.microphone.isHidden = !defaults.bool(forKey: "launcherVoice")
        pill.coding.isHidden = !defaults.bool(forKey: "launcherCoding")
        contentView = pill
        setContentSize(NSSize(width: compactWidth(at: preferredScale), height: 36 * preferredScale))
        pill.bar.onLayoutChange = { [weak self] in
            self?.resize(expanded: false, immediate: true)
        }
        pill.coding.action = { [weak self] in
            guard let self, codingEnabled, isVisible else { return }
            pill.barVisible.toggle()
            resize(expanded: false, immediate: true)
        }
        pill.onHover = { [weak self] over in
            // Resizing the panel may emit an exit even with the pointer still on the mic.
            guard let self, !pill.barVisible, over != isExpanded, frame.contains(NSEvent.mouseLocation) == over else { return }
            resize(expanded: over)
        }
        pill.onDrag = { [weak self] delta, end in self?.drag(delta, finished: end) }
    }

    override func orderOut(_ sender: Any?) {
        pill.bar.picker?.dismiss()
        super.orderOut(sender)
    }

    func showAtSavedPosition() {
        let id = defaults.string(forKey: "launcherDisplay")
        guard let screen = NSScreen.screens.first(where: { PanelPositions.identifier($0) == id }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        anchor = CGPoint(x: area.midX, y: area.maxY - 12 - 18 * preferredScale)
        if PanelPositions.identifier(screen) == id,
           let saved = defaults.array(forKey: "launcherAnchor") as? [Double], saved.count == 2 {
            anchor = CGPoint(x: area.minX + area.width * saved[0], y: area.minY + area.height * saved[1])
        }
        resize(expanded: false, screen: screen)
        orderFrontRegardless()
    }

    private func resize(expanded: Bool, screen current: NSScreen? = nil, immediate: Bool = false) {
        guard dragOrigin == nil, let area = (current ?? screen ?? NSScreen.main)?.visibleFrame else { return }
        pill.bar.picker?.dismiss()
        isExpanded = expanded && !pill.barVisible
        // On narrow remote desktops reserve enough room for a paged Vibe strip.
        let minWidth = compactWidth(at: 1) + (pill.barVisible ? VibeBar.minimumWidth : 0)
        let scale = min(preferredScale, floor(36 * (area.width - 2) / minWidth) / 36)
        let compactWidth = compactWidth(at: scale)
        let compact = Placement.clamped(CGRect(x: anchor.x - compactWidth / 2, y: anchor.y - 18 * scale,
                                               width: compactWidth, height: 36 * scale), in: area)
        var target = compact
        let left = compact.minX - area.minX
        if pill.barVisible {
            pill.bar.fit(maxWidth: floor((area.width - compactWidth) / scale))
            let barWidth = ceil(pill.bar.bounds.width * scale)
            // Keep the toggle and microphone under the pointer, even near the left edge.
            let right = area.maxX - compact.maxX
            if left < barWidth || right < barWidth {
                pill.barOnLeft = left >= right
            }
            if pill.barOnLeft { target.origin.x -= barWidth }
            target.size.width += barWidth
        } else if isExpanded {
            let fixedRight = pill.accessoryWidth > 0
            let growth = fixedRight ? min(40 * scale, left) : 40 * scale
            target.origin.x -= fixedRight ? growth : growth / 2
            target.size.width += growth
        }
        let fit = Placement.clamped(target, in: area)
        if immediate || pill.barVisible || current != nil || !isVisible || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            // Supersede an in-flight hover animation before changing the button layout.
            if isVisible {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0
                    animator().setFrame(fit, display: true)
                }
            }
            setFrame(fit, display: true)
            pill.positionControls()
        } else {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                animator().setFrame(fit, display: true)
            }
        }
    }

    private func drag(_ delta: CGPoint, finished: Bool) {
        let origin = dragOrigin ?? frame.origin
        dragOrigin = origin
        let next = CGRect(origin: CGPoint(x: origin.x + delta.x, y: origin.y + delta.y), size: frame.size)
        let center = CGPoint(x: next.midX, y: next.midY)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? self.screen ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        let fit = Placement.clamped(next, in: area)
        setFrameOrigin(fit.origin)
        guard finished else { return }
        dragOrigin = nil
        let scale = fit.height / 36
        let right = fit.maxX - (pill.barVisible && !pill.barOnLeft ? ceil(pill.bar.bounds.width * scale) : 0)
        anchor = CGPoint(x: pill.accessoryWidth > 0 ? right - compactWidth(at: scale) / 2 : fit.midX, y: fit.midY)
        defaults.set(PanelPositions.identifier(screen), forKey: "launcherDisplay")
        defaults.set([(anchor.x - area.minX) / area.width, (anchor.y - area.minY) / area.height], forKey: "launcherAnchor")
        resize(expanded: fit.contains(NSEvent.mouseLocation), screen: screen)
    }
}

final class LauncherPill: NSView {
    let microphone = Tile(frame: NSRect(x: 0, y: 0, width: 34, height: 34))
    let coding = Tile(frame: NSRect(x: 0, y: 1, width: 34, height: 34))
    let bar: VibeBar
    var barOnLeft = true
    var accessoryWidth: CGFloat { (microphone.isHidden ? 0 : 36) + (coding.isHidden ? 0 : 36) }
    var barVisible: Bool {
        get { !bar.isHidden }
        set {
            bar.isHidden = !newValue
            coding.selected = newValue
            coding.toolTip = newValue ? "收起 Vibe Coding" : "展开 Vibe Coding"
            coding.setAccessibilityLabel(coding.toolTip)
        }
    }
    var onVoice: ((Tile) -> Void)?
    var toggle: (() -> Void)?
    var openMenu: ((NSView) -> Void)?
    var openSettings: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    var onDrag: ((CGPoint, Bool) -> Void)?
    var keyboardVisible = false {
        didSet {
            setAccessibilityLabel(keyboardVisible ? "收起 A5 OSK" : "显示 A5 OSK")
            needsDisplay = true
        }
    }
    private static let holdDuration: TimeInterval = 0.5
    private var start: (point: CGPoint, time: TimeInterval)?
    private var moved = false
    private var holdTimer: Timer?
    private var held = false { didSet { needsDisplay = true } }

    init(defaults: UserDefaults) {
        bar = VibeBar(defaults: defaults)
        super.init(frame: NSRect(x: 0, y: 0, width: 134, height: 36))
        bar.isHidden = true
        addSubview(bar)
        coding.style = .launcherButton
        coding.icon = "chevron.left.forwardslash.chevron.right"
        coding.toolTip = "展开 Vibe Coding"
        coding.setAccessibilityElement(true)
        coding.setAccessibilityRole(.button)
        coding.setAccessibilityLabel(coding.toolTip)
        addSubview(coding)
        microphone.style = .launcherButton
        microphone.icon = "mic.fill"
        microphone.toolTip = "豆包语音 · 点按开始或结束"
        microphone.setAccessibilityElement(true)
        microphone.setAccessibilityRole(.button)
        microphone.setAccessibilityLabel("豆包语音")
        microphone.action = { [weak self] in
            guard let self, !microphone.isHidden else { return }
            onVoice?(microphone)
        }
        addSubview(microphone)
        // .inVisibleRect follows every animation frame. Replacing this area during
        // the animation would generate spurious exit/enter pairs under the pointer.
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        toolTip = "点按开合键盘 · 长按打开设置 · 拖动调整位置 · 右键打开菜单"
    }
    required init?(coder: NSCoder) { fatalError() }
    // With scaled bounds AppKit can skip resizeSubviews during a window animation.
    // Reposition after the new frame and its coordinate transform are in effect.
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        positionControls()
    }

    func positionControls() {
        // Lay out in the original 36-point coordinate space. AppKit scales drawing,
        // tracking areas, hit testing and shortcut drag coordinates together.
        guard frame.height > 0 else { return }
        let logicalSize = NSSize(width: frame.width * 36 / frame.height, height: 36)
        if bounds.size != logicalSize { setBoundsSize(logicalSize) }
        let right = bounds.width - (barVisible && !barOnLeft ? bar.bounds.width : 0)
        bar.setFrameOrigin(NSPoint(x: barOnLeft ? 0 : right, y: 0))
        microphone.setFrameOrigin(NSPoint(x: right - 36, y: 1))
        coding.setFrameOrigin(NSPoint(x: right - accessoryWidth, y: 1))
        needsDisplay = true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func accessibilityPerformPress() -> Bool { toggle?(); return true }
    override func mouseEntered(with event: NSEvent) { if start == nil { onHover?(true) } }
    override func mouseExited(with event: NSEvent) { if start == nil { onHover?(false) } }
    override func rightMouseDown(with event: NSEvent) { openMenu?(self) }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { openMenu?(self); return }
        start = (screenPoint(event), event.timestamp)
        moved = false
        held = false
        holdTimer?.invalidate()
        let timer = Timer(timeInterval: Self.holdDuration, repeats: false) { [weak self] _ in
            guard let self, self.start != nil, !self.moved, self.openSettings != nil else { return }
            self.held = true
        }
        holdTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) { track(event, finished: false) }
    override func mouseUp(with event: NSEvent) { track(event, finished: true) }

    private func screenPoint(_ event: NSEvent) -> CGPoint {
        event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
    }

    private func track(_ event: NSEvent, finished: Bool) {
        guard let start else { return }
        let p = screenPoint(event)
        let delta = CGPoint(x: p.x - start.point.x, y: p.y - start.point.y)
        if !moved && hypot(delta.x, delta.y) >= 4 {
            moved = true
            holdTimer?.invalidate()
            held = false
        }
        if moved { onDrag?(delta, finished) }
        if finished {
            self.start = nil
            holdTimer?.invalidate()
            let settings = openSettings != nil && event.timestamp - start.time >= Self.holdDuration
            held = false
            if !moved {
                if settings { openSettings?() }
                else { toggle?() }
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 18, yRadius: 18)
        NSColor(white: start == nil ? 0.035 : 0.15, alpha: 0.98).setFill()
        shape.fill()
        NSColor(white: 1, alpha: 0.22).setStroke()
        shape.stroke()
        let offset: CGFloat = barVisible && barOnLeft ? bar.bounds.width : 0
        let keyboardWidth = bounds.width - accessoryWidth - (barVisible ? bar.bounds.width : 0)
        let expanded = keyboardWidth >= 125
        let label = held ? "设置" : (expanded ? (keyboardVisible ? "收起键盘" : "显示键盘") : "OSK")
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium).applying(.init(paletteColors: [.white]))
        let icon = NSImage(systemSymbolName: held ? "gearshape" : "keyboard", accessibilityDescription: nil)?.withSymbolConfiguration(config)
        if let icon {
            icon.draw(at: NSPoint(x: offset + 13, y: (bounds.height - icon.size.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
        }
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.white]
        let size = (label as NSString).size(withAttributes: attributes)
        (label as NSString).draw(at: CGPoint(x: offset + (keyboardWidth + 17 - size.width) / 2, y: (bounds.height - size.height) / 2),
                                 withAttributes: attributes)
        (keyboardVisible ? NSColor.systemTeal : NSColor(white: 0.57, alpha: 1)).setFill()
        NSBezierPath(ovalIn: NSRect(x: offset + keyboardWidth - 19, y: 14.5, width: 7, height: 7)).fill()
    }
}
