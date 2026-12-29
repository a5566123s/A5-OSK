import AppKit

extension NSColor {
    convenience init(_ light: Int, dark: Int) {
        self.init(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
    }
    static let tray = NSColor(0xE7EAF1, dark: 0x232630)
    static let face = NSColor(0xFFFFFF, dark: 0x414651)
    static let special = NSColor(0xD6DBE6, dark: 0x323743)
    static let ink = NSColor(0x202737, dark: 0xF5F7FE)
    static let muted = NSColor(0x495468, dark: 0xC4CAD8)
    static let accent = NSColor(0x4059CE, dark: 0x526BDB)
    static let tint = NSColor(0xD4DDFD, dark: 0x364674)
}

final class KeyboardPanel: NSPanel {
    let surface = Surface()
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        // A remote client may mark taps on different keys as consecutive clicks.
        // AppKit otherwise routes the entire multi-click sequence to the first view.
        if (event.type == .leftMouseDown || event.type == .leftMouseUp), event.clickCount > 1,
           let tap = NSEvent.mouseEvent(with: event.type, location: event.locationInWindow,
               modifierFlags: event.modifierFlags, timestamp: event.timestamp, windowNumber: windowNumber,
               context: nil, eventNumber: event.eventNumber, clickCount: 1, pressure: event.pressure) {
            super.sendEvent(tap)
        } else {
            super.sendEvent(event)
        }
    }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 920, height: 335),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "A5 OSK"
        level = .floating
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        contentView = surface
    }
}

final class Surface: NSView {
    var dragHeight: CGFloat = 48
    var dragLocked = false
    var onDragStart: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    private var hoverArea: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        guard !dragLocked, convert(event.locationInWindow, from: nil).y <= dragHeight, let window else { return }
        onDragStart?()
        window.performDrag(with: event)
    }
    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 18, yRadius: 18)
        bounds.fill(using: .clear)
        NSColor.tray.setFill()
        shape.fill()
        NSColor.ink.withAlphaComponent(0.18).setStroke()
        shape.stroke()
    }
}

// The keyboard over the arrow distinguishes this action from a download.
enum BottomKeyboardIcon {
    static let name = "a5.keyboard.bottom"
    static let image = NSImage(size: NSSize(width: 24, height: 24), flipped: true) { rect in
        draw(in: rect, color: .black)
        return true
    }

    static func draw(in rect: CGRect, color: NSColor) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let t = NSAffineTransform()
        t.translateX(by: rect.minX, yBy: rect.minY)
        t.scale(by: rect.width / 24)
        t.concat()
        color.set()
        let path = NSBezierPath(roundedRect: NSRect(x: 2, y: 1.5, width: 20, height: 10), xRadius: 2, yRadius: 2)
        path.lineWidth = 1.6
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: NSPoint(x: 12, y: 14))
        path.line(to: NSPoint(x: 12, y: 20))
        path.move(to: NSPoint(x: 8.5, y: 16.5))
        path.line(to: NSPoint(x: 12, y: 20))
        path.line(to: NSPoint(x: 15.5, y: 16.5))
        path.move(to: NSPoint(x: 4, y: 23))
        path.line(to: NSPoint(x: 20, y: 23))
        path.stroke()
        for x in stride(from: 5, through: 19, by: 3.5) {
            NSBezierPath(roundedRect: NSRect(x: x - 1, y: 4, width: 2, height: 1.8), xRadius: 0.4, yRadius: 0.4).fill()
        }
        NSBezierPath(roundedRect: NSRect(x: 6, y: 7.5, width: 12, height: 1.6), xRadius: 0.6, yRadius: 0.6).fill()
    }
}

// Tracking stays local to this control. No global event taps or keyboard listeners.
final class Tile: NSView {
    enum Style { case normal, special, primary, tool, banner, shortcut, launcherButton, launcherKey }
    var style: Style = .normal
    var title = "" { didSet { needsDisplay = true } }
    var hint = "" { didSet { needsDisplay = true } }
    var icon = "" { didSet { needsDisplay = true } }
    var showsBadge = false { didSet { needsDisplay = true } }
    var isReturnKey = false
    var stackedIcon = false
    var restingColor: NSColor?
    var labelColor: NSColor?
    var hardwareDown = false { didSet { needsDisplay = true } }
    var selected = false { didSet { needsDisplay = true } }
    var size: CGFloat = 16
    var action: (() -> Void)?
    var repeatAction: (() -> Void)?
    var onReorder: ((_ center: NSPoint, _ finished: Bool) -> Void)?
    var onCursorMove: (([UInt16], Bool) -> Void)?
    var onHold: (() -> HoldPicker?)?
    private weak var picker: HoldPicker?
    private var trackpad: SpaceTrackpad?
    private var target: pid_t?
    var onSwipe: ((PinyinDirection) -> Void)?
    var onScroll: ((NSEvent) -> Void)?
    private var swipeState = PinyinSwipe()
    private var pressPoint: NSPoint?
    private var reordering = false
    private var hovered = false { didSet { needsDisplay = true } }
    private var pressed = false { didSet { needsDisplay = true } }
    private var tracker: NSTrackingArea?
    private var timer: Timer?
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracker { removeTrackingArea(tracker) }
        let area = NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracker = area
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func mouseDown(with event: NSEvent) {
        if (style == .launcherButton || style == .launcherKey || style == .shortcut) && event.modifierFlags.contains(.control) {
            rightMouseDown(with: event)
            return
        }
        pressed = true
        swipeState = PinyinSwipe()
        reordering = false
        pressPoint = superview?.convert(event.locationInWindow, from: nil)
        if onCursorMove != nil || onHold != nil {
            target = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if onCursorMove != nil, let pressPoint { trackpad = SpaceTrackpad(origin: pressPoint) }
            if let onHold {
                timer?.invalidate()
                let clock = Timer(timeInterval: 0.42, repeats: false) { [weak self] _ in
                    guard let self, self.pressed, self.window?.isVisible == true,
                          self.target == NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
                    self.picker = onHold()
                }
                RunLoop.main.add(clock, forMode: .common)
                timer = clock
            }
        }
        guard repeatAction != nil else { return }
        action?()
        guard window != nil else { return }
        timer?.invalidate()
        let clock = Timer(timeInterval: 0.075, repeats: true) { [weak self] timer in
            guard let self, self.pressed, self.window?.isVisible == true,
                  NSEvent.pressedMouseButtons & 1 != 0 else { timer.invalidate(); return }
            self.repeatAction?()
        }
        clock.fireDate = Date(timeIntervalSinceNow: 0.43)
        RunLoop.main.add(clock, forMode: .common)
        timer = clock
    }
    private func drag(_ event: NSEvent, finished: Bool) -> Bool {
        guard let pressPoint, let superview else { return false }
        let here = superview.convert(event.locationInWindow, from: nil)
        let dx = here.x - pressPoint.x, dy = here.y - pressPoint.y
        if onCursorMove != nil || onHold != nil {
            guard target == NSWorkspace.shared.frontmostApplication?.processIdentifier else {
                pressed = false
                timer?.invalidate()
                picker?.onDismiss?()
                if trackpad?.dragged == true { onCursorMove?([], true) }
                target = nil
                return true
            }
            if let picker {
                picker.track(here, finished: finished, overKey: frame.contains(here))
                pressed = false
                return true
            }
            if hypot(dx, dy) >= 8 { timer?.invalidate() }
            if let codes = trackpad?.move(to: here), trackpad?.dragged == true {
                pressed = !finished
                onCursorMove?(codes, finished)
                return true
            }
        }
        if let onSwipe {
            let direction = swipeState.update(dx: dx, dy: dy)
            if swipeState.moved { pressed = false }
            if let direction { onSwipe(direction) }
            return swipeState.moved
        }
        guard let onReorder, reordering || hypot(dx, dy) >= 5 else { return false }
        reordering = !finished
        pressed = false
        onReorder(NSPoint(x: frame.midX + dx, y: frame.midY + dy), finished)
        return true
    }

    override func scrollWheel(with event: NSEvent) {
        if let onScroll { onScroll(event) }
        else { super.scrollWheel(with: event) }
    }

    override func swipe(with event: NSEvent) {
        guard let onSwipe, event.deltaX != 0 else { super.swipe(with: event); return }
        onSwipe(event.deltaX > 0 ? .next : .previous)
    }

    override func mouseDragged(with event: NSEvent) {
        if drag(event, finished: false) { return }
        pressed = bounds.contains(convert(event.locationInWindow, from: nil))
    }
    override func mouseUp(with event: NSEvent) {
        timer?.invalidate()
        defer { pressPoint = nil; trackpad = nil; picker = nil; target = nil; pressed = false }
        if drag(event, finished: true) { return }
        let fire = repeatAction == nil && pressed && bounds.contains(convert(event.locationInWindow, from: nil))
        pressed = false
        if fire { action?() }
    }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { timer?.invalidate(); pressed = false; pressPoint = nil }
        super.viewWillMove(toWindow: newWindow)
    }
    override func accessibilityPerformPress() -> Bool { action?(); return true }

    override func accessibilityPerformShowMenu() -> Bool {
        guard icon == "globe", window?.isVisible == true, let onHold else {
            return super.accessibilityPerformShowMenu()
        }
        return onHold() != nil
    }

    private func drawLabel(_ value: String, center: CGFloat, attributes: [NSAttributedString.Key: Any]) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingTail
        var attrs = attributes
        attrs[.paragraphStyle] = style
        let text = value as NSString
        let height = ceil(text.size(withAttributes: attrs).height)
        let rect = NSRect(x: 4, y: (center - height / 2).rounded(), width: bounds.width - 8, height: height)
        text.draw(in: rect, withAttributes: attrs)
    }

    override func draw(_ dirtyRect: NSRect) {
        if style == .launcherButton {
            let active = selected || pressed
            let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2))
            (active ? NSColor.systemTeal : NSColor(white: hovered ? 0.28 : 0.17, alpha: 1)).setFill()
            circle.fill()
            let color: NSColor = active ? .black : .white
            let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold).applying(.init(paletteColors: [color]))
            if let image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
                let origin = NSPoint(x: bounds.midX - image.size.width / 2, y: bounds.midY - image.size.height / 2)
                image.draw(in: NSRect(origin: origin, size: image.size), from: .zero, operation: .sourceOver,
                           fraction: 1, respectFlipped: true, hints: nil)
            }
            return
        }
        let key = style != .tool && style != .banner
        let down = pressed || hardwareDown
        let lit = selected || style == .primary || down
        let foreground: NSColor = hardwareDown ? .black : (lit ? .white : (labelColor ?? (style == .tool ? .muted : .ink)))
        var fill: NSColor = .clear
        switch style {
        case .tool: fill = hovered ? .face : .clear
        case .normal: fill = hovered ? .tint : .face
        case .shortcut: fill = hovered ? .tint : .face
        case .special: fill = hovered ? .tint : .special
        case .primary: fill = .accent
        case .banner: fill = hovered ? .face : .tint
        case .launcherButton: return
        case .launcherKey:
            let confirm = isReturnKey
            let bg = confirm ? NSColor(srgbRed: 0.46, green: 0.85, blue: 0.82, alpha: 1)
                             : NSColor(white: hovered ? 0.30 : 0.18, alpha: 1)
            (pressed ? NSColor.white : (selected || (hovered && confirm) ? .systemTeal : bg)).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 11, yRadius: 11).fill()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: size, weight: .semibold),
                .foregroundColor: confirm || pressed || selected ? NSColor.black : NSColor.white
            ]
            drawLabel(title, center: bounds.midY, attributes: attrs)
            return
        }
        if !hovered, let restingColor { fill = restingColor }
        if lit { fill = pressed ? NSColor(0x293E9C, dark: 0x334B9E) : .accent }
        if hardwareDown { fill = NSColor(0xFFC054, dark: 0xFFB341) }
        let radius: CGFloat = key ? min(10, bounds.height * 0.2) : 8
        let rect = NSRect(x: 0, y: key && down ? 1.5 : 0, width: bounds.width, height: bounds.height - (key ? 1.5 : 0))
        if key && !down {
            NSColor.black.withAlphaComponent(0.17).setFill()
            NSBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: 1.5), xRadius: radius, yRadius: radius).fill()
        }
        fill.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()

        func text(_ value: String, x: CGFloat, y: CGFloat, pt: CGFloat, color: NSColor, weight: NSFont.Weight) {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: pt, weight: weight), .foregroundColor: color]
            if style == .shortcut { drawLabel(value, center: y, attributes: attrs); return }
            let string = value as NSString
            let extent = string.size(withAttributes: attrs)
            string.draw(at: NSPoint(x: (x - extent.width / 2).rounded(), y: (y - extent.height / 2).rounded()), withAttributes: attrs)
        }
        if icon == "a5.split.cursor" {
            let unit = min(rect.width / 38, rect.height / 32, size / 19)
            let line = NSBezierPath()
            func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
                NSPoint(x: rect.midX + x * unit, y: rect.midY + y * unit)
            }
            for sign: CGFloat in [-1, 1] {
                line.move(to: point(-4, sign * 9))
                line.line(to: point(4, sign * 9))
                line.move(to: point(sign * 10, -4))
                line.line(to: point(sign * 14, 0))
                line.line(to: point(sign * 10, 4))
            }
            line.move(to: point(0, -9))
            line.line(to: point(0, 9))
            line.lineCapStyle = .round
            line.lineJoinStyle = .round
            line.lineWidth = max(1.3, 2 * unit)
            foreground.setStroke()
            line.stroke()
            return
        }
        if stackedIcon, let image = NSImage(systemSymbolName: icon, accessibilityDescription: nil) {
            let pt = min(size + 2, rect.height * 0.32)
            let config = NSImage.SymbolConfiguration(pointSize: pt, weight: .medium).applying(.init(paletteColors: [foreground]))
            let symbol = image.withSymbolConfiguration(config) ?? image
            let at = NSPoint(x: rect.midX - symbol.size.width / 2, y: rect.height * 0.31 - symbol.size.height / 2)
            symbol.draw(in: NSRect(origin: at, size: symbol.size), from: .zero, operation: .sourceOver,
                        fraction: 1, respectFlipped: true, hints: nil)
            text(title, x: rect.midX, y: rect.height * 0.73, pt: size, color: foreground, weight: .medium)
            return
        }
        if style == .shortcut {
            func fitted(_ label: String, _ pt: CGFloat) -> CGFloat {
                let font = NSFont.systemFont(ofSize: pt, weight: .medium)
                let width = (label as NSString).size(withAttributes: [.font: font]).width
                return min(pt, max(12, pt * (rect.width - 8) / max(1, width)))
            }
            let stacked = !hint.isEmpty && rect.height >= 39
            text(title, x: rect.midX, y: rect.height * (stacked ? 0.32 : 0.5),
                 pt: fitted(title, size), color: foreground, weight: .medium)
            if stacked {
                text(hint, x: rect.midX, y: rect.height * 0.74,
                     pt: fitted(hint, max(12, size - 3)), color: lit ? foreground : .muted, weight: .medium)
            }
            return
        }
        if icon == BottomKeyboardIcon.name {
            let side = min(size * 1.5, rect.height - 4, rect.width - 4)
            BottomKeyboardIcon.draw(in: CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2,
                                               width: side, height: side), color: foreground)
            return
        }
        var center = rect.midX
        if !icon.isEmpty, let symbol = NSImage(systemSymbolName: icon, accessibilityDescription: nil) {
            let config = NSImage.SymbolConfiguration(pointSize: min(size + 1, rect.height * 0.55), weight: .medium)
                .applying(.init(paletteColors: [foreground]))
            let image = symbol.withSymbolConfiguration(config) ?? symbol
            let titleWidth = (title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .medium)]).width
            let gap: CGFloat = title.isEmpty ? 0 : min(6, max(1, rect.width - image.size.width - titleWidth - 2))
            let origin = NSPoint(x: (rect.width - image.size.width - gap - titleWidth) / 2, y: rect.midY - image.size.height / 2)
            image.draw(in: NSRect(origin: origin, size: image.size), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            if showsBadge {
                let radius = size * 0.25
                let dot = NSBezierPath(ovalIn: NSRect(x: rect.midX + size * 0.38, y: rect.midY - size * 0.82,
                                                     width: radius * 2, height: radius * 2))
                NSColor.tray.setStroke()
                dot.lineWidth = radius * 0.65
                dot.stroke()
                NSColor.systemRed.setFill()
                dot.fill()
            }
            center += (image.size.width + gap) / 2
        }
        if !hint.isEmpty {
            text(hint, x: rect.midX, y: rect.height * 0.265, pt: size * 0.71, color: lit ? foreground : .muted, weight: .medium)
        }
        text(title, x: center, y: rect.midY + (hint.isEmpty ? 0 : rect.height * 0.17), pt: size, color: foreground, weight: .medium)
    }
}

final class Handle: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
