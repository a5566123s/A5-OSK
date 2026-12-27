import AppKit

// Store the fraction of the available travel, independent of screen arrangement and scale.
struct PanelPositions {
    let defaults: UserDefaults

    static func identifier(_ screen: NSScreen) -> String {
        if let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
           let uuid = CGDisplayCreateUUIDFromDisplayID(id.uint32Value)?.takeRetainedValue() {
            return CFUUIDCreateString(nil, uuid) as String
        }
        return screen.localizedName
    }

    var lastScreen: NSScreen? {
        let last = defaults.string(forKey: "lastPanelScreen")
        return NSScreen.screens.first { Self.identifier($0) == last }
    }

    func remember(_ frame: CGRect, on screen: NSScreen) {
        let id = Self.identifier(screen)
        save(frame, area: screen.visibleFrame, id: id)
        defaults.set(id, forKey: "lastPanelScreen")
    }

    func save(_ frame: CGRect, area: CGRect, id: String) {
        let fit = Placement.clamped(frame, in: area)
        let x = (fit.minX - area.minX) / max(1, area.width - frame.width)
        let y = (fit.minY - area.minY) / max(1, area.height - frame.height)
        defaults.set([Double(x), Double(y)], forKey: "position." + id)
    }

    func preferred(size: CGSize, area: CGRect, id: String) -> CGRect {
        var origin = CGPoint(x: area.midX - size.width / 2, y: area.minY + 18)
        if let saved = defaults.array(forKey: "position." + id) as? [Double],
           saved.count == 2, saved.allSatisfy({ $0.isFinite && (0...1).contains($0) }) {
            origin.x = area.minX + (area.width - size.width) * saved[0]
            origin.y = area.minY + (area.height - size.height) * saved[1]
        }
        return Placement.clamped(CGRect(origin: origin, size: size), in: area)
    }

    func importLegacyPosition() {
        guard defaults.string(forKey: "lastPanelScreen") == nil,
              let stored = defaults.string(forKey: "position") else { return }
        let rect = NSRectFromString(stored)
        guard !rect.isEmpty, let screen = NSScreen.screens.first(where: {
            $0.frame.contains(CGPoint(x: rect.midX, y: rect.midY))
        }) else { return }
        remember(rect, on: screen)
    }
}

// The panel never takes focus. Track its entire surface, including the gaps between keys.
final class PanelFade {
    let panel: KeyboardPanel
    let defaults: UserDefaults
    private var delay: Timer?
    private var dimmed = false
    var physicalInput = false {
        didSet { if oldValue != physicalInput { refresh() } }
    }
    var enabled: Bool {
        get { defaults.bool(forKey: "autoFade") }
        set { defaults.set(newValue, forKey: "autoFade"); refresh() }
    }
    var opacity: CGFloat {
        get { CGFloat(defaults.double(forKey: "opacity")) }
        set { defaults.set(Double(newValue), forKey: "opacity"); refresh() }
    }
    init(panel: KeyboardPanel, defaults: UserDefaults) {
        self.panel = panel
        self.defaults = defaults
        defaults.register(defaults: ["autoFade": true, "opacity": 1.0])
        panel.alphaValue = opacity
        panel.surface.onHover = { [weak self] inside in self?.hover(inside) }
    }

    func refresh() {
        hover(!panel.isVisible || panel.frame.contains(NSEvent.mouseLocation))
    }

    func hover(_ inside: Bool) {
        delay?.invalidate()
        delay = nil
        if inside || physicalInput || !enabled || !panel.isVisible {
            setDimmed(false)
        } else {
            delay = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
                guard let self, self.panel.isVisible, self.enabled, !self.physicalInput,
                      !self.panel.frame.contains(NSEvent.mouseLocation) else { return }
                self.setDimmed(true)
            }
        }
    }

    private func setDimmed(_ value: Bool) {
        let alpha = value ? min(0.48, opacity) : opacity
        guard value != dimmed || panel.alphaValue != alpha else { return }
        dimmed = value
        NSAnimationContext.runAnimationGroup { context in
            context.duration = panel.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                ? (value ? 0.22 : 0.08) : 0
            panel.animator().alphaValue = alpha
        }
    }
}
