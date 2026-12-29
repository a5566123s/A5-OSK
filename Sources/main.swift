import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let keyboard = Keyboard()
    private let voice = VoiceShortcut()
    private lazy var autoShow = AutoShow(keyboard: keyboard)
    private let launcher = LauncherPanel()
    private let lockKeyboard = LockKeyboardLink()
    private lazy var settings = SettingsModel(keyboard: keyboard, launcher: launcher,
                                              autoShow: autoShow, lockKeyboard: lockKeyboard)
    private var settingsWindow: SettingsWindow?
    private var awaitingAccess = false
    private var item: NSStatusItem!
    private var timer: Timer?
    private var requested = false
    private var restarting = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        ShortcutNameEditor.shared.keyboard = keyboard
        item = StatusMenu.install(target: self, action: #selector(toggle))
        settings.onWide = { [weak self] wide in
            if let item = self?.item { StatusMenu.setWide(wide, on: item) }
        }
        settings.openPrivacy = { [weak self] in self?.access() }
        settings.openLockSettings = { [weak self] in self?.showLockScreenKeyboardSettings() }
        StatusMenu.setWide(settings.wide, on: item)
        launcher.pill.openSettings = { [weak self] in self?.showSettings() }
        launcher.pill.toggle = { [weak self] in self?.changeVisibility() }
        launcher.pill.openMenu = { [weak self] view in self?.showMenu(from: view) }
        launcher.pill.keyboardVisible = keyboard.panel.isVisible
        keyboard.onVisibilityChange = { [weak self] visible in self?.launcher.pill.keyboardVisible = visible }
        if settings.floating { launcher.showAtSavedPosition() }
        keyboard.onVoice = { [weak self] button in self?.voice.toggle(from: button) }
        launcher.pill.onVoice = { [weak self] button in
            guard let self else { return }
            guard keyboard.sender.permitted else { access(); return }
            voice.toggle(from: button)
        }
        keyboard.vibeBar = launcher.pill.bar
        launcher.pill.bar.bindMacros(to: keyboard)
        launcher.pill.bar.onCustom = { [weak self] in
            self?.keyboard.chooseVibeKey { [weak self] item in self?.launcher.pill.bar.refresh(showing: item) }
        }
        launcher.pill.bar.send = { [weak self] stroke in
            guard let self, !keyboard.recording else { return }
            guard keyboard.sender.permitted else { access(); return }
            keyboard.sender.send(stroke)
        }
        keyboard.onAccess = { [weak self] in self?.access() }
        keyboard.onOptions = { [weak self] _ in self?.showSettings() }
        keyboard.onInputMenu = { [weak self] in self?.inputs($0) }
        autoShow.configure()
        lockKeyboard.refresh()
        awaitingAccess = !keyboard.sender.permitted
        if awaitingAccess || autoShow.mode == .off || CommandLine.arguments.contains(Relaunch.showFlag) {
            keyboard.show()
            autoShow.avoidCurrentFocus()
        } else {
            keyboard.layout(centered: true)
        }
        settings.updates.launchUpdate = { [weak self] url in
            guard let self else { return false }
            let show = self.keyboard.panel.isVisible && !self.autoShow.automatic && self.keyboard.sender.permitted
            return await withCheckedContinuation { continuation in
                Relaunch.start(appURL: url, show: show) { continuation.resume(returning: $0) }
            }
        }
        settings.updates.didInstall = { NSApp.terminate(nil) }
        settings.updates.schedule()
        if CommandLine.arguments.contains("--check-for-updates") {
            settings.updates.check()
            settings.selectPage(.about)
            showSettings()
        } else if CommandLine.arguments.contains("--show-settings") { showSettings() }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.awaitingAccess && self.keyboard.sender.permitted {
                self.awaitingAccess = false
                if self.autoShow.mode != .off { self.keyboard.hide() }
            }
            self.keyboard.refresh()
            self.autoShow.checkConnection()
            self.lockKeyboard.refresh()
            if self.settingsWindow?.isVisible == true { self.settings.refresh() }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func screensChanged() {
        if settings.floating { launcher.showAtSavedPosition() }
        guard let screen = keyboard.panel.screen ?? NSScreen.main else { return }
        keyboard.layout(centered: true, screenFrame: screen.visibleFrame)
        keyboard.place(on: screen)
        autoShow.avoidCurrentFocus()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        keyboard.show()
        autoShow.avoidCurrentFocus()
        return true
    }

    @objc private func toggle() {
        guard let event = NSApp.currentEvent, StatusMenu.isMenuClick(event.type, modifiers: event.modifierFlags),
              let button = item.button else { changeVisibility(); return }
        showMenu(from: button)
    }

    private func showMenu(from button: NSView) {
        let menu = StatusMenu.make(visible: keyboard.panel.isVisible, launcherVisible: settings.floating,
                                   settings: { [weak self] in self?.showSettings() },
                                   toggle: { [weak self] in self?.changeVisibility() },
                                   toggleLauncher: settings.toggleLauncher,
                                   restart: { [weak self] in self?.restart() },
                                   quit: { [weak self] in self?.quit() })
        let y = button.isFlipped ? button.bounds.maxY : button.bounds.minY
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: y), in: button)
    }

    @objc private func restart() {
        guard !restarting, settings.updates.installing == nil else { return }
        restarting = true
        let show = keyboard.panel.isVisible && !autoShow.automatic && keyboard.sender.permitted
        Relaunch.start(appURL: Bundle.main.bundleURL, show: show) { [weak self] success in
            if success { NSApp.terminate(nil); return }
            self?.restarting = false
            let alert = NSAlert()
            alert.messageText = "无法重新启动 A5 OSK"
            alert.informativeText = "当前键盘仍在运行。请确认 A5 OSK 还在原来的位置。"
            alert.runModal()
        }
    }

    private func access() {
        guard !AXIsProcessTrusted() else { keyboard.refresh(); return }
        if !requested {
            requested = true
            if CGRequestPostEventAccess() && AXIsProcessTrusted() { keyboard.refresh(); return }
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func showSettings() {
        if settingsWindow == nil { settingsWindow = SettingsWindow(model: settings) }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
        settingsWindow?.present(on: screen)
    }

    private func showLockScreenKeyboardSettings() {
        let instructions = "前往「系统设置」→「锁定屏幕」→「辅助功能选项」，勾选「辅助功能键盘」。"
        let alert = NSAlert()
        alert.messageText = "锁屏键盘设置"
        alert.informativeText = "日常锁屏请在 A5 OSK 设置里勾选「锁屏键盘联动」，并保留菜单栏的输入法菜单。联动会调用系统的「显示虚拟键盘」和「隐藏虚拟键盘」，不会关闭你手动打开的键盘。\n\n若还要在所有用户的登录窗口使用系统键盘，" + instructions
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if let url = URL(string: "x-apple.systempreferences:com.apple.Lock-Screen-Settings.extension"),
           NSWorkspace.shared.open(url) { return }

        let fallback = NSAlert()
        fallback.messageText = "无法打开锁定屏幕设置"
        fallback.informativeText = "请手动" + instructions
        fallback.addButton(withTitle: "好")
        fallback.runModal()
    }

    private func entry(_ menu: NSMenu, _ name: String, _ action: Selector, value: Int = 0, checked: Bool = false) {
        let row = menu.addItem(withTitle: name, action: action, keyEquivalent: "")
        row.target = self
        row.tag = value
        row.state = checked ? .on : .off
    }

    private func inputs(_ view: NSView) {
        let menu = NSMenu()
        let selected = InputMethod.current?.id
        for method in InputMethod.available {
            entry(menu, method.name, #selector(choose), checked: selected == method.id)
            menu.items.last?.representedObject = method.id
        }
        menu.addItem(.separator())
        entry(menu, "键盘设置…", #selector(openKeyboard))
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.maxY), in: view)
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              InputMethod.available.first(where: { $0.id == id })?.select() == true else { NSSound.beep(); return }
        keyboard.refresh()
    }
    @objc private func openKeyboard() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { NSWorkspace.shared.open(url) }
    }
    @objc private func changeVisibility() {
        if keyboard.panel.isVisible { keyboard.hide() }
        else { keyboard.show(); autoShow.avoidCurrentFocus() }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard settings.updates.installing != nil else { return .terminateNow }
        settings.selectPage(.about)
        showSettings()
        return .terminateCancel
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

// Non-interactive update check. Launch through Finder's "open -n" for app attribution.
if CommandLine.arguments.contains("--check-accessibility") {
    print("AXIsProcessTrusted=\(AXIsProcessTrusted())")
    print("CGPreflightPostEventAccess=\(CGPreflightPostEventAccess())")
    exit(0)
}

UserDefaults.standard.importVikeySettings()
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
