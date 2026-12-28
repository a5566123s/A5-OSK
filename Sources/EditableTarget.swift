import ApplicationServices
import Foundation

enum EditableTarget {
    // Query roles and geometry only. Never fetch an editor's value or selected text.
    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result
    }

    private static func element(_ subject: AXUIElement, _ key: String) -> AXUIElement? {
        guard let result = attribute(subject, key), CFGetTypeID(result) == AXUIElementGetTypeID() else { return nil }
        return (result as! AXUIElement)
    }

    private static func rect(_ item: AXUIElement) -> CGRect? {
        guard let position = attribute(item, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = attribute(item, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    static func accepts(role: String, enabled: Bool?, editable: Bool?, settable: Bool?) -> Bool {
        guard enabled != false, editable != false else { return false }
        switch role {
        case "AXTextField", "AXTextArea", "AXSearchField", "AXSecureTextField":
            return editable == true || settable != false
        case "AXComboBox", "AXGroup", "AXWebArea":
            return editable == true || settable == true
        default: return false
        }
    }

    private static func accepts(_ item: AXUIElement) -> Bool {
        guard let role = attribute(item, kAXRoleAttribute) as? String else { return false }
        var writable = DarwinBoolean(false)
        let status = AXUIElementIsAttributeSettable(item, kAXValueAttribute as CFString, &writable)
        return accepts(role: role, enabled: attribute(item, kAXEnabledAttribute) as? Bool,
                       editable: attribute(item, "AXEditable") as? Bool, settable: status == .success ? writable.boolValue : nil)
    }

    struct Hit {
        let editable: Bool?
        let bounds: CGRect?
    }

    // Manual opening has no click in the editor. For multiline controls ask
    // for the insertion point's screen bounds, never the text of the range.
    private static func insertionPoint(_ item: AXUIElement, in frame: CGRect) -> CGPoint? {
        guard attribute(item, kAXRoleAttribute) as? String == "AXTextArea",
              let range = attribute(item, kAXSelectedTextRangeAttribute),
              CFGetTypeID(range) == AXValueGetTypeID() else { return nil }
        var selection = CFRange()
        guard AXValueGetValue(range as! AXValue, .cfRange, &selection), selection.length == 0 else { return nil }
        var result: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(item, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                        range, &result) == .success,
              let result, CFGetTypeID(result) == AXValueGetTypeID() else { return nil }
        var caret = CGRect.zero
        guard AXValueGetValue(result as! AXValue, .cgRect, &caret), caret.height > 0 else { return nil }
        let center = CGPoint(x: caret.midX, y: caret.midY)
        return frame.contains(center) ? center : nil
    }

    static func focused(pid: pid_t) -> (bounds: CGRect, caret: CGPoint?)? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.16)
        guard let focus = element(app, kAXFocusedUIElementAttribute), accepts(focus),
              let frame = rect(focus) else { return nil }
        return (frame, insertionPoint(focus, in: frame))
    }

    // Both the hit test and AX frames are in global Quartz coordinates, origin at top left.
    static func at(_ point: CGPoint, pid: pid_t) -> Hit {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.16)
        let focused = element(app, kAXFocusedUIElementAttribute)
        if let focused, accepts(focused), let frame = rect(focused),
           frame.insetBy(dx: -2, dy: -2).contains(point) { return Hit(editable: true, bounds: frame) }

        var hit: AXUIElement?
        let result = AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &hit)
        guard result == .success else { return Hit(editable: result == .cannotComplete ? nil : false, bounds: nil) }
        // A click on the text or placeholder can hit a child of the actual control.
        for _ in 0..<5 {
            guard let current = hit else { break }
            if accepts(current) {
                if focused.map({ CFEqual(current, $0) }) == true || attribute(current, kAXFocusedAttribute) as? Bool == true {
                    return Hit(editable: true, bounds: rect(current))
                }
            }
            hit = element(current, kAXParentAttribute)
        }
        return Hit(editable: false, bounds: nil)
    }
}
