import AppKit
import Carbon

struct Stroke: Equatable {
    let code: CGKeyCode
    var flags: CGEventFlags = []
    var repeating = false

    func events(from source: CGEventSource?) -> [CGEvent] {
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) else { return [] }
        down.flags = flags
        up.flags = flags
        if repeating { down.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
        return [down, up]
    }
}

struct KeyboardState {
    static let modifiers: [UInt16: CGEventFlags] = [
        56: .maskShift, 60: .maskShift, 59: .maskControl, 58: .maskAlternate, 55: .maskCommand
    ]
    private(set) var pending: CGEventFlags = []
    private(set) var capitals = false

    mutating func clear() { pending = [] }

    func active(_ code: UInt16) -> Bool {
        if code == 57 { return capitals }
        return Self.modifiers[code].map { pending.contains($0) } ?? false
    }

    func shifted(_ key: KeySpec) -> Bool {
        let letter = key.label.count == 1 && key.label.first?.isLetter == true
        return pending.contains(.maskShift) != (letter && capitals)
    }

    mutating func press(_ key: KeySpec) -> Stroke? {
        let code = key.code
        if let flag = Self.modifiers[code] {
            pending.formSymmetricDifference(flag)
            return nil
        }
        if code == 57 {
            capitals.toggle()
            return nil
        }
        var flags = pending
        clear()
        // Local caps lock never changes the hardware keyboard or the user's input source.
        if flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty {
            if shiftedForCaps(key) { flags.formSymmetricDifference(.maskShift) }
        }
        if (123...126).contains(code) { flags.formUnion([.maskNumericPad, .maskSecondaryFn]) }
        if [115,116,117,119,121].contains(code) || KeyLayout.functionRow.dropFirst().contains(where: { $0.code == code }) {
            flags.insert(.maskSecondaryFn)
        }
        return Stroke(code: code, flags: flags)
    }

    private func shiftedForCaps(_ key: KeySpec) -> Bool {
        capitals && key.label.count == 1 && key.label.first?.isLetter == true
    }
}

// UU Remote can keep tapping the last pixel after typing hides the pointer.
// Its synthesized mouse clicks have event number zero. Reassert the current
// position without a click, drag or cursor warp, only for those split taps.
struct SplitPointerRefresh {
    let position: CGPoint
    let target: pid_t

    init?(split: Bool, event: NSEvent, position: CGPoint, target: pid_t) {
        guard split, event.type == .leftMouseUp, event.eventNumber == 0 else { return nil }
        self.position = position
        self.target = target
    }

    func event(at current: CGPoint, buttons: Int, frontmost: pid_t?, source: CGEventSource?) -> CGEvent? {
        guard current == position, buttons == 0, frontmost == target else { return nil }
        return CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                       mouseCursorPosition: current, mouseButton: .left)
    }
}

final class EventSender {
    private let source = CGEventSource(stateID: .privateState)
    var permitted: Bool { AXIsProcessTrusted() || CGPreflightPostEventAccess() }

    init() {
        source?.localEventsSuppressionInterval = 0
    }

    func send(_ stroke: Stroke) {
        guard permitted else { return }
        for event in stroke.events(from: source) { event.post(tap: .cghidEventTap) }
    }

    func refreshPointer(_ refresh: SplitPointerRefresh) {
        guard let current = CGEvent(source: nil)?.location else { return }
        refresh.event(at: current, buttons: NSEvent.pressedMouseButtons,
                      frontmost: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                      source: source)?.post(tap: .cghidEventTap)
    }
}

struct InputMethod {
    let source: TISInputSource
    private func property(_ key: CFString) -> String {
        guard let value = TISGetInputSourceProperty(source, key) else { return "" }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
    }
    var id: String { property(kTISPropertyInputSourceID) }
    var name: String { property(kTISPropertyLocalizedName) }
    static func isChinese(_ identifier: String) -> Bool {
        let id = identifier.lowercased()
        return [".scim.", ".tcim.", "pinyin", "sogou", "doubaoime", "baiduinput"].contains(where: id.contains)
    }
    var chinese: Bool {
        if Self.isChinese(id) { return true }
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return false }
        let languages = Unmanaged<CFArray>.fromOpaque(raw).takeUnretainedValue() as? [String]
        return languages?.first?.hasPrefix("zh") == true
    }
    var abbreviation: String {
        if chinese { return "中" }
        if id.contains(".Japanese") { return "日" }
        if id.hasPrefix("com.apple.keylayout.") { return "英" }
        return String(name.prefix(2))
    }

    static var current: InputMethod? {
        guard let item = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return InputMethod(source: item)
    }

    static var available: [InputMethod] {
        let filter = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as Any,
                      kTISPropertyInputSourceIsSelectCapable as String: true] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() else { return [] }
        return (list as! [TISInputSource]).map(InputMethod.init)
    }

    func select() -> Bool { TISSelectInputSource(source) == noErr }

    static func toggleTarget() -> InputMethod? {
        let methods = available
        let english = methods.first { $0.id == "com.apple.keylayout.ABC" || $0.id == "com.apple.keylayout.US" }
        let selected = current
        if selected?.chinese == true, let english {
            UserDefaults.standard.set(selected?.id, forKey: "lastChinese")
            return english
        }
        let saved = UserDefaults.standard.string(forKey: "lastChinese")
        let chinese = methods.first { $0.id == saved && $0.chinese } ?? methods.first { $0.chinese }
        guard english != nil else { return nil }
        return chinese
    }

    static func toggle() -> Bool {
        toggleTarget()?.select() == true
    }
}
