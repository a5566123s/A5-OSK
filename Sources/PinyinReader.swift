import AppKit
import Carbon

// Only read known IME candidate trees. Never ask the editor for its text.
struct PinyinContext: Equatable {
    enum Provider: Equatable {
        case doubao, apple
        case japanese(String) // Retain the exact mode to invalidate pending taps on a switch.

        init?(_ id: String) {
            switch id {
            case "com.bytedance.inputmethod.doubaoime.pinyin": self = .doubao
            case "com.apple.inputmethod.SCIM.ITABC": self = .apple
            case "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese",
                 "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese.Katakana",
                 "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese.HalfWidthKana",
                 "com.apple.inputmethod.Kotoeri.KanaTyping.Japanese",
                 "com.apple.inputmethod.Kotoeri.KanaTyping.Japanese.Katakana",
                 "com.apple.inputmethod.Kotoeri.KanaTyping.Japanese.HalfWidthKana":
                self = .japanese(id)
            default: return nil
            }
        }
    }

    let provider: Provider
    let target: pid_t
    let owner: pid_t

    static func current() -> Self? {
        guard !IsSecureEventInputEnabled(), AXIsProcessTrusted(),
              let id = InputMethod.current?.id, let provider = Provider(id),
              let target = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              target > 0, target != getpid() else { return nil }
        if provider != .doubao { return Self(provider: provider, target: target, owner: target) }
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.bytedance.inputmethod.doubaoime")
        guard let owner = apps.first?.processIdentifier else { return nil }
        return Self(provider: provider, target: target, owner: owner)
    }
}

struct PinyinPage {
    let context: PinyinContext
    let focus: AXUIElement
    let window: AXUIElement
    let items: [PinyinCandidate]
    let buttons: [AXUIElement]
    var appleRange: AppleCandidateRange?
    var selectedIndex: Int? = 0

    func matches(_ other: Self) -> Bool {
        context == other.context && CFEqual(focus, other.focus) && CFEqual(window, other.window)
            && items == other.items && appleRange == other.appleRange && selectedIndex == other.selectedIndex
    }
}

enum PinyinReader {
    private static func attribute(_ item: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(item, name as CFString, &result) == .success else { return nil }
        return result
    }

    private static func children(_ item: AXUIElement, _ key: String = kAXChildrenAttribute) -> [AXUIElement] {
        attribute(item, key) as? [AXUIElement] ?? []
    }

    // Retrieve only the page being shown. A single syllable can have hundreds of matches.
    private static func buttons(in list: AXUIElement, range: Range<Int>) -> [AXUIElement] {
        var result: CFArray?
        guard AXUIElementCopyAttributeValues(list, kAXChildrenAttribute as CFString, range.lowerBound,
                                             range.count, &result) == .success else { return [] }
        return result as? [AXUIElement] ?? []
    }

    static func allowed(role: String, subrole: String?) -> Bool {
        guard subrole != "AXSecureTextField" else { return false }
        return ["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox", "AXWebArea"].contains(role)
    }

    static func editor(_ pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        guard let raw = attribute(app, kAXFocusedUIElementAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        let focus = raw as! AXUIElement
        var subrole: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(focus, kAXSubroleAttribute as CFString, &subrole)
        guard result == .success || result == .attributeUnsupported || result == .noValue,
              let role = attribute(focus, kAXRoleAttribute) as? String,
              allowed(role: role, subrole: subrole as? String) else { return nil }
        return focus
    }

    // Doubao exposes a pair of static labels (selection number, text) per cell,
    // followed by unnumbered controls. Never infer a missing number from position.
    private static func doubao(_ group: AXUIElement) -> [PinyinCandidate] {
        var items = [PinyinCandidate]()
        // In the expanded panel only the active row has number labels.
        // It can start well past the first dozen cells.
        for cell in children(group) {
            let labels = children(cell)
            guard labels.count == 2,
                  let label = attribute(labels[0], kAXValueAttribute) as? String,
                  let number = PinyinCandidate.parseNumber(label) else {
                if !items.isEmpty { break }
                continue
            }
            guard let text = attribute(labels[1], kAXValueAttribute) as? String,
                  let item = PinyinCandidate(number: number, text: text) else { return [] }
            items.append(item)
        }
        return items
    }

    static func read(_ context: PinyinContext, continuing previous: PinyinPage? = nil) -> PinyinPage? {
        guard !IsSecureEventInputEnabled() else { return nil }
        let owner = AXUIElementCreateApplication(context.owner)
        AXUIElementSetMessagingTimeout(owner, 0.1)
        for window in children(owner, kAXWindowsAttribute).prefix(6) {
            if context.provider != .doubao && attribute(window, kAXSubroleAttribute) as? String != "AXUnknown" { continue }
            let roots = children(window)
            guard let group = roots.first else { continue }
            let role = attribute(group, kAXRoleAttribute) as? String
            switch context.provider {
            case .apple, .japanese:
                guard role == "AXList", attribute(group, kAXIdentifierAttribute) as? String == "InputMethodCandidateList" else { continue }
            case .doubao:
                guard roots.count == 1, role == "AXGroup" else { continue }
            }
            guard LockSession.locked == false, let focus = editor(context.target) else { return nil }
            var appleRange: AppleCandidateRange?
            var buttons = [AXUIElement]()
            var items = [PinyinCandidate]()
            switch context.provider {
            case .apple, .japanese:
                // Expanded lists may repeat buttons in AXVisibleChildren.
                // Use it for the native starting position, never as an ordered page.
                let visible = children(group, kAXVisibleChildrenAttribute)
                guard let first = visible.first, let title = attribute(first, kAXTitleAttribute) as? String else { return nil }
                var count = 0
                let haveCount = AXUIElementGetAttributeValueCount(group, kAXChildrenAttribute as CFString, &count) == .success
                let capacity = min(9, visible.count)
                if haveCount, count >= capacity, let head = self.buttons(in: group, range: 0..<1).first,
                   let start = CFEqual(head, first) ? 0 : children(group).firstIndex(where: { CFEqual($0, first) }),
                   start < count {
                    var slice = AppleCandidateRange(nativeStart: start, count: count, capacity: capacity,
                                                    anchor: title, start: start)
                    if let previous, previous.context == context, CFEqual(previous.focus, focus), CFEqual(previous.window, window) {
                        slice = slice.continuing(previous.appleRange)
                    }
                    appleRange = slice
                    buttons = self.buttons(in: group, range: slice.range)
                    guard buttons.count == slice.range.count else { return nil }
                } else {
                    // Some clients expose only the current row. Preserve direct selection.
                    buttons = Array(visible.prefix(capacity))
                }
                for button in buttons {
                    guard attribute(button, kAXRoleAttribute) as? String == "AXButton",
                          let title = attribute(button, kAXTitleAttribute) as? String,
                          let item = PinyinCandidate(number: items.count + 1, text: title) else { return nil }
                    items.append(item)
                }
            case .doubao:
                items = doubao(group)
            }
            if PinyinCandidate.validPage(items) {
                var page = PinyinPage(context: context, focus: focus, window: window, items: items,
                                      buttons: buttons, appleRange: appleRange)
                // Space cycles through Japanese conversions without changing
                // the button titles. Mirror the highlight even on the same row.
                if case .japanese = context.provider,
                   let selected = children(group, kAXSelectedChildrenAttribute).first {
                    page.selectedIndex = buttons.firstIndex { CFEqual($0, selected) }
                }
                return page
            }
        }
        return nil
    }

    private static func active(_ page: PinyinPage) -> Bool {
        guard !IsSecureEventInputEnabled(), LockSession.locked == false,
              let focus = editor(page.context.target), CFEqual(focus, page.focus) else { return false }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == page.context.target
    }

    static func turn(_ direction: PinyinDirection, on page: PinyinPage) -> PinyinPage? {
        guard active(page) else { return nil }
        switch page.context.provider {
        case .apple, .japanese:
            guard let next = page.appleRange?.moved(direction) else { return page }
            var requested = page
            requested.appleRange = next
            return read(page.context, continuing: requested)
        case .doubao:
            // Page Up/Down are non-printing, unlike - and =. Always read back
            // the IME's actual numbered row, including at either boundary.
            let stroke = Stroke(code: CGKeyCode(direction == .next ? kVK_PageDown : kVK_PageUp),
                                flags: [.maskSecondaryFn, .maskNumericPad])
            for event in stroke.events(from: CGEventSource(stateID: .privateState)) {
                event.postToPid(page.context.target)
            }
            Thread.sleep(forTimeInterval: 0.065)
            return read(page.context)
        }
    }

    // On a serial background queue. An AX timeout can still mean the IME
    // committed the selection. Never retry with a digit or insert text directly.
    static func choose(_ item: PinyinCandidate, on page: PinyinPage) {
        guard let index = page.items.firstIndex(of: item), active(page) else { return }
        switch page.context.provider {
        case .apple, .japanese:
            guard page.buttons.indices.contains(index) else { return }
            let button = page.buttons[index]
            guard attribute(button, kAXTitleAttribute) as? String == item.text else { return }
            AXUIElementSetMessagingTimeout(button, 0.2)
            AXUIElementPerformAction(button, kAXPressAction as CFString)
        case .doubao:
            let source = CGEventSource(stateID: .privateState)
            for event in Stroke(code: item.keyCode).events(from: source) { event.postToPid(page.context.target) }
        }
    }
}
