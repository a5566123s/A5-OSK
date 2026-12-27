import AppKit
import Carbon

// Read only the current state of keys represented by visible OSK buttons.
// No event tap, character conversion, sequence buffer, or keyboard event posting.
final class HardwareHighlights {
    private let panel: KeyboardPanel
    private let fade: PanelFade
    private let defaults: UserDefaults
    private var timer: Timer?
    private var targets: [(CGKeyCode, Tile)] = []

    var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: "highlightPhysicalKeys")
            sync()
        }
    }

    init(panel: KeyboardPanel, fade: PanelFade, defaults: UserDefaults) {
        self.panel = panel
        self.fade = fade
        self.defaults = defaults
        defaults.register(defaults: ["highlightPhysicalKeys": true])
        enabled = defaults.bool(forKey: "highlightPhysicalKeys")
    }

    deinit { timer?.invalidate() }

    func bind(_ keys: [(KeySpec, Tile)]) {
        clear()
        targets = keys.compactMap { spec, tile in
            spec.code == 1000 ? nil : (spec.code, tile)
        }
        for case let tile as Tile in panel.surface.subviews where tile.style == .tool {
            if tile.title == "esc" { targets.append((CGKeyCode(kVK_Escape), tile)) }
            if tile.title == "Fn" { targets.append((CGKeyCode(kVK_Function), tile)) }
        }
    }

    func sync() {
        timer?.invalidate()
        timer = nil
        clear()
        guard enabled, panel.isVisible else { return }
        let clock = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            guard let self, self.panel.isVisible, self.enabled else { timer.invalidate(); return }
            self.refresh(secure: IsSecureEventInputEnabled()) { CGEventSource.keyState(.hidSystemState, key: $0) }
        }
        timer = clock
        RunLoop.main.add(clock, forMode: .common)
    }

    func refresh(secure: Bool, isDown: (CGKeyCode) -> Bool) {
        guard enabled, panel.isVisible, !secure else { clear(); return }
        var active = false
        for (code, tile) in targets {
            // The layout has a single Command, Option and Control but two Shift keys.
            let down: Bool
            switch Int(code) {
            case kVK_Command: down = isDown(code) || isDown(CGKeyCode(kVK_RightCommand))
            case kVK_Option: down = isDown(code) || isDown(CGKeyCode(kVK_RightOption))
            case kVK_Control: down = isDown(code) || isDown(CGKeyCode(kVK_RightControl))
            default: down = isDown(code)
            }
            if tile.hardwareDown != down { tile.hardwareDown = down }
            active = active || down
        }
        fade.physicalInput = active
    }

    private func clear() {
        for (_, tile) in targets where tile.hardwareDown { tile.hardwareDown = false }
        fade.physicalInput = false
    }
}
