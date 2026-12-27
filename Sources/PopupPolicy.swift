import Foundation

enum AutoMode: String, CaseIterable {
    case disconnected, always, off

    var title: String {
        switch self {
        case .disconnected: return "仅未连接实体键盘时"
        case .always: return "每次点按输入框"
        case .off: return "关闭自动弹出"
        }
    }
}

enum PopupAction: Equatable { case show, hide, none }

// A window drag can end with a global mouse-up even though it began locally.
struct ExternalClickTracker {
    private var pressed = false

    mutating func mouseDown() { pressed = true }
    mutating func cancel() { pressed = false }
    mutating func mouseUp() -> Bool {
        defer { pressed = false }
        return pressed
    }
}

struct PopupPolicy {
    static func action(mode: AutoMode, connected: Bool, editable: Bool?, visible: Bool, automatic: Bool) -> PopupAction {
        if visible && !automatic { return .none }
        if mode == .off || (mode == .disconnected && connected) {
            return visible ? .hide : .none
        }
        if editable == true && !visible { return .show }
        if editable == false && visible { return .hide }
        return .none
    }
}
