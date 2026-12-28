import AppKit

@main
@MainActor
struct StatusMenuTests {
    static func main() {
        _ = NSApplication.shared

        precondition(!StatusMenu.isMenuClick(.leftMouseUp, modifiers: []))
        precondition(StatusMenu.isMenuClick(.rightMouseUp, modifiers: []))
        precondition(StatusMenu.isMenuClick(.leftMouseUp, modifiers: .control))

        checkMenu(visible: true, toggleTitle: "隐藏键盘", otherToggleTitle: "显示键盘")
        checkMenu(visible: false, toggleTitle: "显示键盘", otherToggleTitle: "隐藏键盘")
    }

    private static func checkMenu(visible: Bool, toggleTitle: String, otherToggleTitle: String) {
        var calls: [String] = []
        let menu = StatusMenu.make(
            visible: visible,
            settings: { calls.append("settings") },
            toggle: { calls.append("toggle") },
            restart: { calls.append("restart") },
            quit: { calls.append("quit") }
        )

        precondition(calls.isEmpty, "Building the menu should not invoke its actions")
        precondition(menu.item(withTitle: otherToggleTitle) == nil)
        precondition(menu.item(withTitle: "设置")?.submenu == nil)

        for (title, expectedCall) in [
            (toggleTitle, "toggle"),
            ("设置", "settings"),
            ("重新启动 A5 OSK", "restart"),
            ("退出 A5 OSK", "quit"),
        ] {
            let index = menu.indexOfItem(withTitle: title)
            precondition(index >= 0, "Missing menu item: \(title)")
            calls.removeAll()
            menu.performActionForItem(at: index)
            precondition(calls == [expectedCall], "Unexpected callbacks for \(title): \(calls)")
        }
    }
}
