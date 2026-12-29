import AppKit
import SwiftUI

enum SettingsPage: String, CaseIterable {
    case size = "大小", popup = "自动弹出", display = "显示与位置"
    case entry = "入口与按键", privacy = "锁屏与权限", about = "关于与更新"

    var icon: String {
        switch self {
        case .size: return "arrow.left.and.right"
        case .popup: return "hand.tap"
        case .display: return "circle.lefthalf.filled"
        case .entry: return "square.grid.2x2"
        case .privacy: return "lock"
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
    @Published var page: SettingsPage = .size
    private(set) var devices: [HardwareKeyboard]?
    var onWide: (Bool) -> Void = { _ in }
    var openPrivacy: () -> Void = {}
    var openLockSettings: () -> Void = {}
    var close: () -> Void = {}

    init(keyboard: Keyboard, launcher: LauncherPanel, autoShow: AutoShow,
         lockKeyboard: LockKeyboardLink, defaults: UserDefaults = .standard, updates: UpdateChecker? = nil) {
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
        page = value
    }

    // Changes can also originate on the keyboard, from a device or in System Settings.
    private var lastState = [Int]()
    func refresh(force: Bool = false) {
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
