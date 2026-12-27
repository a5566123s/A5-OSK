import AppKit

/// Interact only with the macOS input menu, never with loginwindow or the password field.
enum SystemKeyboard {
    private static let domain = "com.apple.universalaccess" as CFString
    static var isOn: Bool? {
        CFPreferencesAppSynchronize(domain)
        return (CFPreferencesCopyAppValue("virtualKeyboardOnOff" as CFString, domain) as? NSNumber)?.boolValue
    }

    private static func attribute(_ item: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(item, key as CFString, &value) == .success else { return nil }
        return value
    }

    private static func children(_ item: AXUIElement) -> [AXUIElement] {
        attribute(item, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func press(_ item: AXUIElement) -> Bool {
        AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
    }

    // The menu is populated asynchronously. AXPress can time out while the
    // menu tracks, so use the menu and the resulting setting as evidence.
    static func setVisible(_ visible: Bool) async -> Bool {
        guard !Task.isCancelled, AXIsProcessTrusted(), isOn == !visible, LockSession.locked == visible,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextInputMenuAgent").first
        else { return false }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.3)
        guard let raw = attribute(root, kAXExtrasMenuBarAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID(),
              let item = children(raw as! AXUIElement).first,
              attribute(item, kAXRoleAttribute) as? String == kAXMenuBarItemRole else { return false }

        let titles = visible ? ["显示虚拟键盘", "显示键盘显示程序", "Show Keyboard Viewer", "顯示鍵盤檢視器"]
                             : ["隐藏虚拟键盘", "隐藏键盘显示程序", "Hide Keyboard Viewer", "隱藏鍵盤檢視器"]
        // Do not operate a menu the user already opened.
        guard attribute(item, kAXSelectedAttribute) as? Bool != true else { return false }
        _ = press(item)
        // A cached menu can expose enabled items before AppKit starts tracking.
        // Let the system finish opening it before sending a second AX action.
        try? await Task.sleep(nanoseconds: 220_000_000)
        var ownMenu: AXUIElement?
        for _ in 0..<18 {
            if let menu = children(item).first, attribute(menu, kAXRoleAttribute) as? String == kAXMenuRole {
                ownMenu = menu
                let options = children(menu)
                if let command = options.first(where: { titles.contains(attribute($0, kAXTitleAttribute) as? String ?? "") }) {
                    guard !Task.isCancelled, LockSession.locked == visible, isOn == !visible else { break }
                    guard attribute(command, kAXEnabledAttribute) as? Bool == true else { break }
                    _ = press(command)
                    for _ in 0..<15 {
                        if isOn == visible { return true }
                        try? await Task.sleep(nanoseconds: 60_000_000)
                    }
                    return isOn == visible
                }
            }
            if Task.isCancelled { break }
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
        if let ownMenu { AXUIElementPerformAction(ownMenu, kAXCancelAction as CFString) }
        return false
    }
}

final class LockKeyboardLink: NSObject {
    private let defaults = UserDefaults.standard
    private var policy = LockKeyboardPolicy()
    private var applying: Task<Void, Never>?
    private var lastLock: Bool?
    private var attempts = 0
    private(set) var failed = false

    var enabled: Bool {
        get { defaults.bool(forKey: "linkLockKeyboard") }
        set {
            defaults.set(newValue, forKey: "linkLockKeyboard")
            if !newValue && !policy.ownsKeyboard { applying?.cancel() }
            lastLock = nil
            failed = false
            refresh()
        }
    }

    override init() {
        super.init()
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(sessionChanged(_:)),
                name: Notification.Name(name), object: nil, suspensionBehavior: .deliverImmediately)
        }
    }

    deinit { DistributedNotificationCenter.default().removeObserver(self) }

    @objc private func sessionChanged(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }

    // Also called by the existing 1 s timer, covering missed notifications
    // and display wake. Never open a menu on an ordinary unlocked tick.
    func refresh() {
        guard applying == nil, enabled || policy.ownsKeyboard, let locked = LockSession.locked else { return }
        if lastLock != locked {
            attempts = 0
            lastLock = locked
            if locked { failed = false }
        }
        if !locked && !policy.ownsKeyboard {
            policy = LockKeyboardPolicy()
            return
        }
        guard attempts < 2, !(locked && policy.ownsKeyboard) else { return }
        var next = policy
        guard let target = next.update(enabled: enabled, locked: locked, keyboardOn: SystemKeyboard.isOn) else {
            policy = next
            return
        }
        attempts += 1
        applying = Task { @MainActor [weak self] in
            if target { try? await Task.sleep(nanoseconds: 250_000_000) }
            let changed = await SystemKeyboard.setVisible(target)
            guard let self else { return }
            if changed {
                policy = next
                failed = false
            } else if attempts >= 2 && LockSession.locked == locked {
                failed = true
            }
            applying = nil
            if lastLock != LockSession.locked || !enabled { refresh() }
        }
    }
}
