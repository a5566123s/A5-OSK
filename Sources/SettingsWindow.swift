import AppKit
import SwiftUI
import ServiceManagement

enum SettingsPage: String, CaseIterable {
    case size = "大小", popup = "自动弹出", display = "显示与位置"
    case entry = "入口与按键", privacy = "启动与权限", about = "关于与更新"

    var icon: String {
        switch self {
        case .size: return "arrow.left.and.right"
        case .popup: return "hand.tap"
        case .display: return "circle.lefthalf.filled"
        case .entry: return "square.grid.2x2"
        case .privacy: return "power.circle"
        case .about: return "info.circle"
        }
    }
}

// Settings reuse the live app objects so the keyboard and the window share one source of truth.
final class SettingsModel: ObservableObject {
    let keyboard: Keyboard
    let launcher: LauncherPanel
    let autoShow: AutoShow
    let lockKeyboard: LockKeyboardLink
    let updates: UpdateChecker
    private let defaults: UserDefaults
    private let loginItem: LoginItem
    @Published private(set) var loginStatus: SMAppService.Status = .notRegistered
    @Published private(set) var loginError: String?
    @Published private(set) var loginKeyboard: Bool?
    @Published private(set) var fileVault: Startup.FileVault?
    private var checkingVault = false
    @Published var page: SettingsPage = .size
    private(set) var devices: [HardwareKeyboard]?
    var onWide: (Bool) -> Void = { _ in }
    var openPrivacy: () -> Void = {}
    var openLockSettings: () -> Void = {}
    var replayOnboarding: () -> Void = {}
    var close: () -> Void = {}

    init(keyboard: Keyboard, launcher: LauncherPanel, autoShow: AutoShow,
         lockKeyboard: LockKeyboardLink, defaults: UserDefaults = .standard, updates: UpdateChecker? = nil,
         loginItem: LoginItem = LoginItem()) {
        self.loginItem = loginItem
        self.keyboard = keyboard
        self.launcher = launcher
        self.autoShow = autoShow
        self.lockKeyboard = lockKeyboard
        self.defaults = defaults
        self.updates = updates ?? UpdateChecker(defaults: defaults)
        keyboard.updateAvailable = self.updates.showBadge
        self.updates.onBadge = { [weak keyboard] visible in keyboard?.updateAvailable = visible }
        defaults.register(defaults: ["wideMenuItem": true, "showLauncher": true])
    }

    var showAtLaunch: Bool {
        get { Startup.showKeyboard(defaults: defaults, mode: autoShow.mode) }
        set { defaults.set(newValue, forKey: Startup.showKey) }
    }

    func toggleLogin() {
        loginError = nil
        do {
            try loginItem.toggle()
            refreshLogin()
            if loginStatus == .notFound {
                loginError = "系统无法确认登录项，请在「登录时打开」列表中核对 A5 OSK。"
            }
        } catch {
            refreshLogin()
            loginError = "登录项未能更改。系统提示「" + error.localizedDescription + "」"
        }
    }

    func openLoginItems() { loginItem.openSettings() }

    func refreshLogin() {
        let status = loginItem.status()
        if status != loginStatus {
            loginStatus = status
            loginError = nil
        }
        let enabled = Startup.loginKeyboard()
        if enabled != loginKeyboard { loginKeyboard = enabled }
    }

    // Set an explicit target. A status change in System Settings while the guide
    // is open must never turn an intended registration into an unregistration.
    func setLogin(_ enabled: Bool) {
        loginError = nil
        refreshLogin()
        guard loginStatus != .requiresApproval, (loginStatus == .enabled) != enabled else { return }
        do {
            if enabled { try loginItem.register() } else { try loginItem.unregister() }
            refreshLogin()
            if loginStatus != .requiresApproval && (loginStatus == .enabled) != enabled {
                loginError = "系统未能确认更改。请在「系统设置 → 通用 → 登录项」中核对。"
            }
        } catch {
            refreshLogin()
            loginError = "登录项未能更改。系统提示「" + error.localizedDescription + "」"
        }
    }

    var onboardingPreferences: OnboardingPreferences {
        let percent = keyboard.screenWidthPercent
        let mode = keyboard.splitMode
        return OnboardingPreferences(
            width: percent > 0 ? .percent(percent) : .points(Int(keyboard.width)),
            auto: autoShow.mode, gap: keyboard.splitPercent,
            layout: OnboardingLayout(tablet: keyboard.tabletSplit, mode: mode,
                                     lastTool: mode == .blank ? SplitMode.lastActive(defaults) : mode),
            launch: showAtLaunch, lock: lockKeyboard.enabled, login: loginStatus == .enabled)
    }

    func applyOnboarding(_ draft: OnboardingPreferences, from old: OnboardingPreferences) {
        if draft.width != old.width {
            switch draft.width {
            case .points(let value): keyboard.width = CGFloat(value)
            case .percent(let value): keyboard.screenWidthPercent = value
            }
        }
        if draft.gap != old.gap { keyboard.splitPercent = draft.gap }
        if draft.layout.tablet != old.layout.tablet { keyboard.tabletSplit = draft.layout.tablet }
        if draft.layout != old.layout {
            keyboard.splitMode = draft.layout.mode
            if draft.layout.mode == .blank {
                defaults.set(draft.layout.lastTool.rawValue, forKey: "splitCenterLastActive")
            }
        }
        if draft.auto != old.auto { autoShow.mode = draft.auto }
        // A previously unset launch preference follows auto mode. Preserve the
        // value shown on the review page even if the new preset turns auto off.
        if draft.launch != old.launch || (draft.auto != old.auto && showAtLaunch != draft.launch) {
            showAtLaunch = draft.launch
        }
        if draft.lock != old.lock { lockKeyboard.enabled = draft.lock }
        if keyboard.panel.isVisible, draft.width != old.width || draft.gap != old.gap || draft.layout != old.layout {
            if let screen = keyboard.panel.screen { keyboard.place(on: screen) }
            else { keyboard.layout() }
            autoShow.avoidCurrentFocus()
        }
        refresh(force: true)
    }

    private func refreshVault() {
        guard !checkingVault else { return }
        checkingVault = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = Startup.FileVault.read()
            DispatchQueue.main.async { [weak self] in
                self?.fileVault = result
                self?.checkingVault = false
            }
        }
    }

    var wide: Bool {
        get { defaults.bool(forKey: "wideMenuItem") }
        set { defaults.set(newValue, forKey: "wideMenuItem"); onWide(newValue) }
    }
    var floating: Bool {
        get { defaults.bool(forKey: "showLauncher") }
        set {
            defaults.set(newValue, forKey: "showLauncher")
            if newValue { launcher.showAtSavedPosition() }
            else { launcher.orderOut(nil) }
        }
    }

    func toggleLauncher() {
        change { floating.toggle() }
    }

    func change(_ action: () -> Void) {
        objectWillChange.send()
        action()
    }

    func selectWidth(points: Int) {
        change { keyboard.width = CGFloat(points); showKeyboard() }
    }

    func selectWidth(percent: Int) {
        change { keyboard.screenWidthPercent = percent; showKeyboard() }
    }

    func showKeyboard() {
        keyboard.show()
        autoShow.avoidCurrentFocus()
    }

    func selectPage(_ value: SettingsPage) {
        if value == .popup { devices = HardwareKeyboard.devices() }
        if value == .privacy { refreshLogin(); refreshVault() }
        page = value
    }

    // Changes can also originate on the keyboard, from a device or in System Settings.
    private var lastState = [Int]()
    func refresh(force: Bool = false) {
        if page == .privacy {
            refreshLogin()
            if force { refreshVault() }
        }
        let next = [keyboard.panel.isVisible ? 1 : 0, keyboard.dragLocked ? 1 : 0,
                    SplitMode.allCases.firstIndex(of: keyboard.splitMode) ?? 0, keyboard.missingPresets.count,
                    keyboard.textLibrary.historyEnabled ? 1 : 0, lockKeyboard.failed ? 1 : 0,
                    AXIsProcessTrusted() ? 1 : 0]
        let connected = page == .popup ? HardwareKeyboard.devices() : nil
        guard force || next != lastState || devices != connected else { return }
        objectWillChange.send()
        lastState = next
        devices = connected
    }
}

final class SettingsWindow: NSPanel {
    private let model: SettingsModel
    override var canBecomeKey: Bool { true }

    init(model: SettingsModel) {
        self.model = model
        super.init(contentRect: NSRect(x: 0, y: 0, width: 800, height: 624),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "A5 OSK 设置"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        isMovableByWindowBackground = true
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        minSize = NSSize(width: 560, height: 405)
        let glass = NSVisualEffectView(frame: NSRect(origin: .zero, size: frame.size))
        glass.blendingMode = .behindWindow
        glass.material = .underWindowBackground
        glass.state = .active
        contentView = glass
        let view = NSHostingView(rootView: SettingsView(model: model))
        view.sizingOptions = []
        view.frame = glass.bounds
        view.autoresizingMask = [.width, .height]
        glass.addSubview(view)
        model.close = { [weak self] in self?.close() }
        setFrameAutosaveName("A5Settings")
    }

    func present(on screen: NSScreen?) {
        model.refresh(force: true)
        if isMiniaturized { deminiaturize(nil) }
        if !isVisible, let area = (screen ?? NSScreen.main)?.visibleFrame {
            var rect = frame
            rect.size.width = min(rect.width, area.width - 16)
            rect.size.height = min(rect.height, area.height - 16)
            rect.origin = CGPoint(x: area.midX - rect.width / 2, y: area.midY - rect.height / 2)
            if model.keyboard.panel.isVisible {
                rect = Placement.avoiding(model.keyboard.frame, preferred: rect, in: area)
            }
            setFrame(Placement.clamped(rect, in: area), display: false)
        }
        makeKeyAndOrderFront(nil)
    }

    override func cancelOperation(_ sender: Any?) { close() }
}
