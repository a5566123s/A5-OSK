import AppKit

/// Keep the remote client's touch stream on the pad until release. Moving
/// the system cursor on each drag would feed synthetic deltas back into it.
struct PointerAction: Equatable {
    enum Kind: Equatable { case move, left, right, scroll(Int32) }
    let kind: Kind
    let target: CGPoint // AppKit, global points

    func events(screenTop: CGFloat, source: CGEventSource?) -> [CGEvent] {
        let at = CGPoint(x: target.x, y: screenTop - target.y)
        switch kind {
        case .move:
            guard let event = CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                                      mouseCursorPosition: at, mouseButton: .left) else { return [] }
            return [event]
        case .left, .right:
            let right = kind == .right
            let button: CGMouseButton = right ? .right : .left
            guard let down = CGEvent(mouseEventSource: source, mouseType: right ? .rightMouseDown : .leftMouseDown,
                                     mouseCursorPosition: at, mouseButton: button),
                  let up = CGEvent(mouseEventSource: source, mouseType: right ? .rightMouseUp : .leftMouseUp,
                                   mouseCursorPosition: at, mouseButton: button) else { return [] }
            for event in [down, up] { event.setIntegerValueField(.mouseEventClickState, value: 1) }
            return [down, up]
        case .scroll(let delta):
            guard let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1,
                                      wheel1: delta, wheel2: 0, wheel3: 0) else { return [] }
            event.location = at
            return [event]
        }
    }
}

private final class PointerMarker: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 26, height: 26),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = .popUpMenu
        collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace, .ignoresCycle]
        let mark = NSImageView(frame: NSRect(x: 0, y: 0, width: 26, height: 26))
        mark.image = NSImage(size: mark.frame.size, flipped: false) { _ in
            let ring = NSBezierPath(ovalIn: NSRect(x: 3, y: 3, width: 20, height: 20))
            NSColor.white.setStroke()
            ring.lineWidth = 5
            ring.stroke()
            NSColor.systemBlue.setStroke()
            ring.lineWidth = 3
            ring.stroke()
            NSColor.systemBlue.setFill()
            NSBezierPath(ovalIn: NSRect(x: 11, y: 11, width: 4, height: 4)).fill()
            return true
        }
        contentView = mark
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class SplitPad: NSView {
    let cursor: Bool
    var selecting = false { didSet { needsDisplay = true } }
    var allowed: () -> Bool = { false }
    var onMove: ((UInt16) -> Void)?
    var post: (PointerAction) -> Void = { action in
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        let source = CGEventSource(stateID: .privateState)
        source?.localEventsSuppressionInterval = 0
        for event in action.events(screenTop: top, source: source) { event.post(tap: .cghidEventTap) }
    }

    private var start: NSPoint?
    private var previous = NSPoint.zero
    private var started: TimeInterval = 0
    private var scrolling = false
    private var moved = false
    private var track: SpaceTrackpad?
    private var pid: pid_t?
    private var target: NSPoint?
    private var marker: PointerMarker?
    private var expiry: Timer?
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    private var rail: CGFloat { cursor ? 0 : min(62, max(24, floor(bounds.width * 0.13))) }
    private var padWidth: CGFloat { bounds.width - rail }

    init(frame: NSRect, cursor: Bool) {
        self.cursor = cursor
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(cursor ? "滑动移动光标" : "滑动移动指针，轻点单击，长按右键，右侧滑动滚屏")
        toolTip = accessibilityLabel()
    }
    required init?(coder: NSCoder) { fatalError() }

    func reset() {
        expiry?.invalidate()
        marker?.orderOut(nil)
        marker = nil
        target = nil
        track = nil
        start = nil
    }

    private func expire() {
        expiry?.invalidate()
        expiry = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in self?.reset() }
    }

    private func showTarget(_ point: NSPoint) {
        target = point
        if marker == nil { marker = PointerMarker() }
        marker?.setFrameOrigin(NSPoint(x: point.x - 13, y: point.y - 13))
        if marker?.isVisible == false { marker?.orderFrontRegardless() }
        expire()
    }

    private func initial(in screen: NSScreen, excluding frame: NSRect) -> NSPoint {
        let visible = screen.visibleFrame
        let above = visible.maxY - frame.maxY > frame.minY - visible.minY
        return NSPoint(x: visible.midX, y: above ? (frame.maxY + visible.maxY) / 2 : (frame.minY + visible.minY) / 2)
    }

    private func emit(_ kind: PointerAction.Kind) {
        guard let window, let screen = window.screen, let target, screen.frame.contains(target),
              !window.frame.contains(target), allowed() else { return }
        post(PointerAction(kind: kind, target: target))
    }

    func click(right: Bool) {
        guard let window, let screen = window.screen, allowed() else { return }
        // Never click a blind location on the very first tap or after expiry.
        guard let target else { showTarget(initial(in: screen, excluding: window.frame)); return }
        guard !window.frame.contains(target) else { return }
        expire()
        emit(right ? .right : .left)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        start = p
        previous = p
        started = event.timestamp
        moved = false
        scrolling = !cursor && p.x >= padWidth
        pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if cursor { track = SpaceTrackpad(origin: p) }
        else if target != nil { expire() }
    }

    override func mouseDragged(with event: NSEvent) { update(event, finished: false) }
    override func mouseUp(with event: NSEvent) { update(event, finished: true) }
    override func rightMouseDown(with event: NSEvent) {
        if !cursor { click(right: true) }
    }

    private func update(_ event: NSEvent, finished: Bool) {
        guard let start, let window, window.isVisible, let screen = window.screen,
              pid == NSWorkspace.shared.frontmostApplication?.processIdentifier else { reset(); return }
        defer { if finished { self.start = nil; track = nil } }
        let p = convert(event.locationInWindow, from: nil)
        if cursor {
            for code in track?.move(to: p) ?? [] { onMove?(code) }
            if finished && track?.dragged == false && bounds.contains(p) {
                let dx = (p.x / bounds.width - 0.5), dy = (p.y / bounds.height - 0.5)
                if max(abs(dx), abs(dy)) > 0.28 {
                    onMove?(abs(dx) >= abs(dy) ? (dx < 0 ? 123 : 124) : (dy < 0 ? 126 : 125))
                }
            }
            return
        }
        guard moved || hypot(p.x - start.x, p.y - start.y) >= 4 else {
            if finished && bounds.contains(p) {
                if scrolling {
                    if target == nil { showTarget(initial(in: screen, excluding: window.frame)) }
                    expire()
                    emit(.scroll(p.y < bounds.midY ? 180 : -180))
                } else { click(right: event.timestamp - started >= 0.5) }
            }
            return
        }
        moved = true
        let dx = p.x - previous.x, dy = p.y - previous.y
        previous = p
        let origin = target ?? initial(in: screen, excluding: window.frame)
        if scrolling {
            if target == nil { showTarget(origin) }
            expire()
            if abs(dy) >= 0.5 { emit(.scroll(Int32(max(-1200, min(1200, -dy * 4))))) }
            return
        }
        let gain = min(6, 1.25 + hypot(dx, dy) / 7)
        let f = screen.frame
        showTarget(NSPoint(x: min(f.maxX - 1, max(f.minX, origin.x + dx * gain)),
                           y: min(f.maxY - 1, max(f.minY, origin.y - dy * gain))))
        if finished { emit(.move) }
    }

    override func draw(_ dirtyRect: NSRect) {
        let blue = NSColor(0x3557CF, dark: 0xADC4FF)
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 14, yRadius: 14)
        NSGradient(starting: NSColor(0xDCE5F5, dark: 0x353E55), ending: NSColor(0xF6F9FF, dark: 0x293143))?.draw(in: path, angle: 90)
        NSColor.muted.withAlphaComponent(0.2).setStroke()
        path.stroke()
        let x = padWidth / 2, y = bounds.midY
        let size = min(22, padWidth / 7, bounds.height / 6)
        NSColor.muted.withAlphaComponent(0.14).setFill()
        for u in stride(from: CGFloat(12), to: padWidth - 6, by: 16) {
            for v in stride(from: CGFloat(12), to: bounds.height - 6, by: 16) where abs(u - x) > size * 3.6 || abs(v - y) > size * 2.6 {
                NSBezierPath(ovalIn: NSRect(x: u, y: v, width: 2, height: 2)).fill()
            }
        }
        func label(_ value: String, _ cx: CGFloat, _ cy: CGFloat, _ pt: CGFloat, _ color: NSColor) {
            let attrs: [NSAttributedString.Key:Any] = [.font: NSFont.systemFont(ofSize: pt, weight: .medium), .foregroundColor: color]
            let extent = (value as NSString).size(withAttributes: attrs)
            (value as NSString).draw(at: NSPoint(x: cx - extent.width/2, y: cy - extent.height/2), withAttributes: attrs)
        }
        let detailed = padWidth >= 128 && bounds.height >= 94
        let cfg = NSImage.SymbolConfiguration(pointSize: max(14, size * 1.35), weight: .medium).applying(.init(paletteColors: [blue]))
        let iconY = detailed ? y - size : y
        if cursor {
            label("│Aa│", x, iconY, max(13, size * 1.15), blue)
            label("‹", 12, y, 20, blue)
            label("›", bounds.maxX - 12, y, 20, blue)
            label("⌃", x, 12, 15, blue)
            label("⌄", x, bounds.height - 14, 15, blue)
        } else {
            if let im = NSImage(systemSymbolName: "cursorarrow.motionlines", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
                im.draw(in: NSRect(x: x - im.size.width/2, y: iconY - im.size.height/2, width: im.size.width, height: im.size.height),
                        from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            let band = NSRect(x: padWidth, y: 5, width: rail - 5, height: bounds.height - 10)
            blue.withAlphaComponent(0.09).setFill()
            NSBezierPath(roundedRect: band, xRadius: 12, yRadius: 12).fill()
            label("⌃", band.midX, 20, 14, blue)
            label("⌄", band.midX, bounds.height - 22, 14, blue)
            blue.withAlphaComponent(0.5).setFill()
            NSBezierPath(roundedRect: NSRect(x: band.midX-2, y: y*0.8, width: 4, height: y*0.4), xRadius: 2, yRadius: 2).fill()
        }
        if detailed {
            label(cursor ? (selecting ? "滑动选择文字" : "滑动移动光标") : "滑动移动指针", x, y + size * 0.65, size, .ink)
            if !cursor { label("轻点单击 · 长按右键", x, y + size * 2, size * 0.73, .muted) }
        }
    }
}
