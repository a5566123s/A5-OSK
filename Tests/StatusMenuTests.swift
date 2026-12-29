import AppKit

@main
@MainActor
struct StatusMenuTests {
    static func main() {
        _ = NSApplication.shared

        precondition(!StatusMenu.isMenuClick(.leftMouseUp, modifiers: []))
        precondition(StatusMenu.isMenuClick(.rightMouseUp, modifiers: []))
        precondition(StatusMenu.isMenuClick(.leftMouseUp, modifiers: .control))

        checkMenu(visible: true, launcherVisible: true, toggleTitle: "隐藏键盘", launcherTitle: "隐藏悬浮球")
        checkMenu(visible: true, launcherVisible: false, toggleTitle: "隐藏键盘", launcherTitle: "显示悬浮球")
        checkMenu(visible: false, launcherVisible: true, toggleTitle: "显示键盘", launcherTitle: "隐藏悬浮球")
        checkMenu(visible: false, launcherVisible: false, toggleTitle: "显示键盘", launcherTitle: "显示悬浮球")
    }

    private static func checkMenu(visible: Bool, launcherVisible: Bool, toggleTitle: String, launcherTitle: String) {
        var calls: [String] = []
        let menu = StatusMenu.make(
            visible: visible,
            launcherVisible: launcherVisible,
            settings: { calls.append("settings") },
            toggle: { calls.append("toggle") },
            toggleLauncher: { calls.append("toggleLauncher") },
            restart: { calls.append("restart") },
            quit: { calls.append("quit") }
        )

        precondition(calls.isEmpty, "Building the menu should not invoke its actions")
        let titles = menu.items.map { $0.isSeparatorItem ? nil : $0.title }
        precondition(titles == [toggleTitle, launcherTitle, "设置", nil, "重新启动 A5 OSK", "退出 A5 OSK"],
                     "Unexpected menu order or titles: \(titles)")
        precondition(menu.item(withTitle: "设置")?.submenu == nil)

        for (title, expectedCall) in [
            (toggleTitle, "toggle"),
            (launcherTitle, "toggleLauncher"),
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
