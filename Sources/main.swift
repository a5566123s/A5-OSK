import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let keyboard = Keyboard()
    private let voice = VoiceShortcut()
    private lazy var autoShow = AutoShow(keyboard: keyboard)
    private let launcher = LauncherPanel()
    private let lockKeyboard = LockKeyboardLink()
    private var wide: Bool {
        get { UserDefaults.standard.bool(forKey: "wideMenuItem") }
        set { UserDefaults.standard.set(newValue, forKey: "wideMenuItem"); StatusMenu.setWide(newValue, on: item) }
    }
    private var floating: Bool {
        get { UserDefaults.standard.bool(forKey: "showLauncher") }
        set {
            UserDefaults.standard.set(newValue, forKey: "showLauncher")
            if newValue { launcher.showAtSavedPosition() }
            else { launcher.orderOut(nil) }
        }
    }
    private var awaitingAccess = false
    private var item: NSStatusItem!
    private var timer: Timer?
    private var requested = false
    private var restarting = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["wideMenuItem": true, "showLauncher": true])
        ShortcutNameEditor.shared.keyboard = keyboard
        item = StatusMenu.install(target: self, action: #selector(toggle))
        StatusMenu.setWide(wide, on: item)
        launcher.pill.toggle = { [weak self] in self?.changeVisibility() }
        launcher.pill.openMenu = { [weak self] view in self?.showMenu(from: view) }
        launcher.pill.keyboardVisible = keyboard.panel.isVisible
        keyboard.onVisibilityChange = { [weak self] visible in self?.launcher.pill.keyboardVisible = visible }
        if floating { launcher.showAtSavedPosition() }
        keyboard.onVoice = { [weak self] button in self?.voice.toggle(from: button) }
        launcher.pill.onVoice = { [weak self] button in
            guard let self else { return }
            guard keyboard.sender.permitted else { access(); return }
            voice.toggle(from: button)
        }
        launcher.pill.bar.onCustom = { [weak self] in
            self?.keyboard.chooseVibeKey { [weak self] item in self?.launcher.pill.bar.refresh(showing: item) }
        }
        launcher.pill.bar.send = { [weak self] stroke in
            guard let self, !keyboard.recording else { return }
            guard keyboard.sender.permitted else { access(); return }
            keyboard.sender.send(stroke)
        }
        keyboard.onAccess = { [weak self] in self?.access() }
        keyboard.onOptions = { [weak self] in self?.settings($0) }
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
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.awaitingAccess && self.keyboard.sender.permitted {
                self.awaitingAccess = false
                if self.autoShow.mode != .off { self.keyboard.hide() }
            }
            self.keyboard.refresh()
            self.autoShow.checkConnection()
            self.lockKeyboard.refresh()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func screensChanged() {
        if floating { launcher.showAtSavedPosition() }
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
        let menu = StatusMenu.make(visible: keyboard.panel.isVisible, settings: preferences(),
                                   toggle: { [weak self] in self?.changeVisibility() },
                                   restart: { [weak self] in self?.restart() },
                                   quit: { [weak self] in self?.quit() })
        let y = button.isFlipped ? button.bounds.maxY : button.bounds.minY
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: y), in: button)
    }

    @objc private func restart() {
        guard !restarting else { return }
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
        guard !keyboard.sender.permitted else { keyboard.refresh(); return }
        if !requested {
            requested = true
            if CGRequestPostEventAccess() { keyboard.refresh(); return }
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func toggleLockKeyboard() {
        if !lockKeyboard.enabled && !AXIsProcessTrusted() {
            access()
            return
        }
        lockKeyboard.enabled.toggle()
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

    private func preferences() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: "点按输入框时自动弹出"))
        for (index, mode) in AutoMode.allCases.enumerated() {
            entry(menu, mode.title, #selector(selectMode), value: index, checked: mode == autoShow.mode)
        }
        let devices = HardwareKeyboard.devices()
        let ignored = autoShow.excluded
        let count = devices?.filter { !ignored.contains($0.id) }.count
        let label = count.map { "实体键盘（已连接 " + String($0) + " 台）" } ?? "实体键盘（未能检测）"
        let deviceItem = menu.addItem(withTitle: label, action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.addItem(.sectionHeader(title: "勾选实际用于打字的设备"))
        for device in devices ?? [] {
            entry(submenu, device.name, #selector(toggleDevice), checked: !ignored.contains(device.id))
            submenu.items.last?.representedObject = device.id
        }
        if devices?.isEmpty == true { submenu.addItem(.sectionHeader(title: "未检测到键盘设备")) }
        if !ignored.isEmpty {
            submenu.addItem(.separator())
            entry(submenu, "恢复识别所有设备", #selector(resetDevices))
        }
        deviceItem.submenu = submenu
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "键盘入口"))
        entry(menu, "加宽菜单栏按钮", #selector(toggleWide), checked: wide)
        entry(menu, "显示悬浮球", #selector(toggleLauncher), checked: floating)
        let sizes = NSMenu()
        for percent in LauncherPanel.scaleOptions {
            let label = percent == 100 ? "100%（标准）" : "\(percent)%"
            entry(sizes, label, #selector(launcherSize), value: percent, checked: launcher.scalePercent == percent)
        }
        menu.addItem(withTitle: "悬浮球大小", action: nil, keyEquivalent: "").submenu = sizes
        entry(menu, "悬浮球显示豆包语音", #selector(toggleVoice), checked: launcher.voiceEnabled)
        entry(menu, "悬浮球显示 Vibe Coding", #selector(toggleCoding), checked: launcher.codingEnabled)
        entry(menu, "高亮实体按键", #selector(toggleHighlights), checked: keyboard.highlights.enabled)
        if let restore = keyboard.restoreMenu() {
            menu.addItem(withTitle: "恢复预设快捷键", action: nil, keyEquivalent: "").submenu = restore
        }
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "键盘大小"))
        let percent = keyboard.screenWidthPercent
        for (width, title) in [(640,"小号"), (780,"紧凑"), (920,"标准"), (1080,"大号"), (1200,"特大")] {
            entry(menu, title, #selector(size), value: width, checked: percent == 0 && Int(keyboard.width) == width)
        }
        for (value, title) in [(80, "屏宽 80%"), (100, "全宽（平板远程）")] {
            entry(menu, title, #selector(relativeSize), value: value, checked: percent == value)
        }
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "不透明度"))
        for percent in [100, 85, 70] {
            entry(menu, String(percent) + "%", #selector(opacity), value: percent, checked: Int((keyboard.opacity * 100).rounded()) == percent)
        }
        menu.addItem(.separator())
        entry(menu, "鼠标离开后自动半透明", #selector(toggleFade), checked: keyboard.fade.enabled)
        entry(menu, "智能避让输入框", #selector(toggleAvoidance), checked: keyboard.smartAvoidance)
        entry(menu, "移到屏幕底部", #selector(resetPosition))
        menu.addItem(.separator())
        entry(menu, "锁屏键盘联动", #selector(toggleLockKeyboard), checked: lockKeyboard.enabled)
        menu.items.last?.toolTip = "锁屏时显示系统辅助功能键盘，解锁后只收起由 A5 OSK 打开的键盘"
        if lockKeyboard.failed {
            menu.addItem(.sectionHeader(title: "联动未完成，请检查输入法菜单与辅助功能权限"))
        }
        menu.addItem(StatusMenu.lockScreenKeyboardSettings { [weak self] in
            self?.showLockScreenKeyboardSettings()
        })
        if !keyboard.sender.permitted { entry(menu, "打开辅助功能设置…", #selector(openAccess)) }
        return menu
    }

    private func settings(_ view: NSView) {
        let menu = preferences()
        menu.addItem(.separator())
        entry(menu, "隐藏键盘", #selector(changeVisibility))
        entry(menu, "重新启动 A5 OSK", #selector(restart))
        entry(menu, "退出 A5 OSK", #selector(quit))
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.maxY), in: view)
    }

    @objc private func selectMode(_ item: NSMenuItem) {
        autoShow.mode = AutoMode.allCases[item.tag]
    }
    @objc private func toggleDevice(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        autoShow.excluded.formSymmetricDifference([id])
    }
    @objc private func resetDevices() { autoShow.excluded = [] }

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
    @objc private func toggleWide() { wide.toggle() }
    @objc private func toggleLauncher() { floating.toggle() }
    @objc private func launcherSize(_ item: NSMenuItem) { launcher.scalePercent = item.tag }
    @objc private func toggleVoice() { launcher.voiceEnabled.toggle() }
    @objc private func toggleCoding() { launcher.codingEnabled.toggle() }
    @objc private func toggleHighlights() { keyboard.highlights.enabled.toggle() }
    @objc private func toggleFade() { keyboard.fade.enabled.toggle() }
    @objc private func toggleAvoidance() {
        keyboard.smartAvoidance.toggle()
        autoShow.configure()
        autoShow.avoidCurrentFocus()
    }
    @objc private func openAccess() { access() }
    @objc private func size(_ item: NSMenuItem) {
        keyboard.width = CGFloat(item.tag)
        keyboard.show()
        autoShow.avoidCurrentFocus()
    }
    @objc private func relativeSize(_ item: NSMenuItem) {
        keyboard.screenWidthPercent = item.tag
        keyboard.show()
        autoShow.avoidCurrentFocus()
    }
    @objc private func opacity(_ item: NSMenuItem) { keyboard.opacity = CGFloat(item.tag) / 100 }
    @objc private func resetPosition() { keyboard.show(centered: true) }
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
