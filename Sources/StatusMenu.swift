import AppKit

enum StatusMenu {
    static func install(target: AnyObject, action: Selector) -> NSStatusItem {
        // Start near the right edge on crowded menu bars. A later ⌘-drag takes precedence.
        let name = "VikeyKeyboard"
        UserDefaults.standard.register(defaults: ["NSStatusItem Preferred Position " + name: 170])
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = name
        item.isVisible = true
        if let button = item.button {
            let symbol = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "A5 OSK 虚拟键盘")
            button.image = symbol?.withSymbolConfiguration(.init(pointSize: 14, weight: .medium))
            button.image?.isTemplate = true
            button.imageScaling = .scaleProportionallyDown
            if button.image == nil { button.title = "A5" }
            button.toolTip = "A5 OSK · 左键显示或隐藏键盘，右键打开菜单"
            button.setAccessibilityLabel("A5 OSK 虚拟键盘")
            button.target = target
            button.action = action
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        return item
    }

    static func setWide(_ wide: Bool, on item: NSStatusItem) {
        item.length = wide ? 76 : NSStatusItem.squareLength
        guard let button = item.button else { return }
        button.title = wide ? "OSK" : (button.image == nil ? "A5" : "")
        button.imagePosition = wide ? .imageLeading : (button.image == nil ? .noImage : .imageOnly)
        button.font = .systemFont(ofSize: 13, weight: .medium)
    }

    static func isMenuClick(_ type: NSEvent.EventType, modifiers: NSEvent.ModifierFlags) -> Bool {
        type == .rightMouseUp || (type == .leftMouseUp && modifiers.contains(.control))
    }

    static func make(visible: Bool, settings: NSMenu, toggle: @escaping () -> Void,
                     restart: @escaping () -> Void, quit: @escaping () -> Void) -> NSMenu {
        let menu = NSMenu(title: "A5 OSK")
        menu.addItem(Command(visible ? "隐藏键盘" : "显示键盘",
                             icon: visible ? "keyboard.chevron.compact.down" : "keyboard", run: toggle))
        let preferences = menu.addItem(withTitle: "设置", action: nil, keyEquivalent: "")
        preferences.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        preferences.submenu = settings
        menu.addItem(.separator())
        menu.addItem(Command("重新启动 A5 OSK", icon: "arrow.clockwise", run: restart))
        menu.addItem(Command("退出 A5 OSK", icon: "power", run: quit))
        return menu
    }

    static func lockScreenKeyboardSettings(run: @escaping () -> Void) -> NSMenuItem {
        Command("锁屏键盘设置…", icon: "lock", run: run)
    }

    final class Command: NSMenuItem {
        private let run: () -> Void

        init(_ title: String, icon: String, run: @escaping () -> Void) {
            self.run = run
            super.init(title: title, action: #selector(invoke), keyEquivalent: "")
            image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
            target = self
        }

        required init(coder: NSCoder) { fatalError("Menu commands are created programmatically") }
        @objc private func invoke() { run() }
    }
}

enum Relaunch {
    static let showFlag = "--show-keyboard"

    static func start(appURL: URL, show: Bool, completion: @escaping (Bool) -> Void) {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        config.activates = false
        if show { config.arguments = [showFlag] }
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { app, error in
            let success = error == nil && app != nil && app?.processIdentifier != ProcessInfo.processInfo.processIdentifier
            DispatchQueue.main.async { completion(success) }
        }
    }
}
