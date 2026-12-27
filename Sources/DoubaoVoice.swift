import AppKit
import Carbon

enum DoubaoVoice {
    static func isDoubao(_ identifier: String?) -> Bool {
        guard let id = identifier?.lowercased() else { return false }
        let bundle = "com.bytedance.inputmethod.doubaoime"
        return id == bundle || id.hasPrefix(bundle + ".")
    }

    // Doubao hands-free mode is bound to a tap of the right Option key on this Mac.
    // Modifier-only shortcuts use flagsChanged, including the device-specific side.
    static func events(source: CGEventSource?) -> [CGEvent] {
        let key = CGKeyCode(kVK_RightOption)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else { return [] }
        down.type = .flagsChanged
        up.type = .flagsChanged
        down.flags = [.maskAlternate, CGEventFlags(rawValue: 0x40)] // NX_DEVICERALTKEYMASK
        up.flags = []
        return [down, up]
    }
}

final class VoiceShortcut {
    private var pending = false
    private let source = CGEventSource(stateID: .privateState)

    func toggle(from button: Tile) {
        guard !pending, let target = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              target != ProcessInfo.processInfo.processIdentifier else { return }
        let switched = !DoubaoVoice.isDoubao(InputMethod.current?.id)
        if switched {
            guard let method = InputMethod.available.first(where: { DoubaoVoice.isDoubao($0.id) }),
                  method.select() else {
                showIssue("请先在系统输入法中启用豆包输入法", at: button)
                return
            }
        }
        pending = true
        button.selected = true
        // TIS selection is asynchronous. Send one tap only after the input method is ready.
        let delay = switched ? 0.28 : 0.0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak button] in
            guard let self else { return }
            self.deliver(to: target, from: button, retries: switched ? 5 : 0)
        }
    }

    private func deliver(to target: pid_t, from button: Tile?, retries: Int) {
        guard let button, !button.isHidden, button.window?.isVisible == true,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == target else {
            button?.selected = false
            pending = false
            return
        }
        guard DoubaoVoice.isDoubao(InputMethod.current?.id) else {
            if retries > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self, weak button] in
                    self?.deliver(to: target, from: button, retries: retries - 1)
                }
            } else {
                pending = false
                button.selected = false
                showIssue("未能切换豆包，请选择可输入文字的位置后重试", at: button)
            }
            return
        }
        let pair = DoubaoVoice.events(source: source)
        guard pair.count == 2 else {
            pending = false
            button.selected = false
            NSSound.beep()
            return
        }
        pair[0].post(tap: .cghidEventTap)
        // Always release, even if the target changes or the panel closes mid-tap.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.065) {
            pair[1].timestamp = DispatchTime.now().uptimeNanoseconds
            pair[1].post(tap: .cghidEventTap)
            button.selected = false
            self.pending = false
        }
    }

    private func showIssue(_ message: String, at button: Tile) {
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: message))
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
    }
}
