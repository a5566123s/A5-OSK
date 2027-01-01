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
    private var guide: OnboardingWindow?
    var firstUse = false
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
        settings.replayOnboarding = { [weak self] in self?.showGuide(replay: true, fromSettings: true) }
        StatusMenu.setWide(settings.wide, on: item)
        launcher.pill.openSettings = { [weak self] in self?.showSettings() }
        launcher.pill.toggle = { [weak self] in self?.changeVisibility() }
        launcher.pill.openMenu = { [weak self] view in self?.showMenu(from: view) }
        launcher.pill.keyboardVisible = keyboard.panel.isVisible
        keyboard.onVisibilityChange = { [weak self] visible in self?.launcher.pill.keyboardVisible = visible }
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
        lockKeyboard.refresh()
        let arguments = CommandLine.arguments
        if OnboardingLaunch.automatic(firstUse: firstUse, arguments: arguments) {
            showGuide(replay: false)
        } else {
            autoShow.configure()
            startKeyboard()
            if arguments.contains(OnboardingLaunch.replayFlag) { showGuide(replay: true) }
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
            self.guide?.model.refresh()
            if self.awaitingAccess && self.keyboard.sender.permitted {
                self.awaitingAccess = false
                if !self.shouldShowAtLaunch { self.keyboard.hide() }
            }
            self.keyboard.refresh()
            self.autoShow.checkConnection()
            self.lockKeyboard.refresh()
            if self.settingsWindow?.isVisible == true { self.settings.refresh() }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    private var shouldShowAtLaunch: Bool {
        settings.showAtLaunch || CommandLine.arguments.contains(Relaunch.showFlag)
    }

    private func startKeyboard() {
        if settings.floating { launcher.showAtSavedPosition() }
        awaitingAccess = !keyboard.sender.permitted
        if awaitingAccess || shouldShowAtLaunch {
            keyboard.show()
            autoShow.avoidCurrentFocus()
        } else {
            keyboard.layout(centered: true)
        }
    }

    private func showGuide(replay: Bool, fromSettings: Bool = false) {
        if let guide { guide.present(); return }
        let screen = settingsWindow?.screen ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
        if fromSettings { settingsWindow?.orderOut(nil) }
        autoShow.suspended = true
        let model = OnboardingModel(settings: settings, replay: replay)
        let panel = OnboardingWindow(model: model)
        guide = panel
        model.close = { [weak self, weak panel] completed in
            guard let self, let panel, self.guide === panel else { return }
            let screen = panel.screen
            panel.close()
            self.guide = nil
            self.autoShow.suspended = false
            if !replay {
                UserDefaults.standard.set(completed ? "completed" : "skipped", forKey: OnboardingLaunch.key)
                self.startKeyboard()
            } else if fromSettings {
                self.settingsWindow?.present(on: screen)
            }
        }
        panel.present(on: screen)
    }

    @objc private func screensChanged() {
        if settings.floating && guide?.model.replay != false { launcher.showAtSavedPosition() }
        guard let screen = keyboard.panel.screen ?? NSScreen.main else { return }
        keyboard.layout(centered: true, screenFrame: screen.visibleFrame)
        keyboard.place(on: screen)
        autoShow.avoidCurrentFocus()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let guide { guide.present(); return true }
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
        if let guide { guide.present(); return }
        if settingsWindow == nil { settingsWindow = SettingsWindow(model: settings) }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
        settingsWindow?.present(on: screen)
    }

    private func showLockScreenKeyboardSettings() {
        let instructions = "前往「系统设置」→「锁定屏幕」→「辅助功能选项」，勾选「辅助功能键盘」。"
        let alert = NSAlert()
        alert.messageText = "登录窗口辅助键盘"
        alert.informativeText = instructions + "\n\n这会影响所有用户的登录窗口，可能需要管理员密码。FileVault 开机解锁时不保证有屏幕键盘，请备好实体键盘。"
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
        if let guide { guide.present(); return }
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

let firstUse = OnboardingLaunch.firstUse(.standard, domain: Bundle.main.bundleIdentifier ?? "local.a5osk.keyboard")
UserDefaults.standard.importVikeySettings()
let app = NSApplication.shared
let delegate = AppDelegate()
delegate.firstUse = firstUse
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
