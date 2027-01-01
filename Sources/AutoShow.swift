import AppKit

final class AutoShow {
    private let keyboard: Keyboard
    private let defaults: UserDefaults
    private let queue = DispatchQueue(label: "local.a5osk.detect", qos: .userInitiated)
    private var monitor: Any?
    private var externalClick = ExternalClickTracker()
    private var revision = 0
    private var pending: DispatchWorkItem?
    private(set) var automatic = false
    private var checkingConnection = false
    var suspended = false {
        didSet { if oldValue != suspended { configure() } }
    }

    var mode: AutoMode {
        get { AutoMode(rawValue: defaults.string(forKey: "autoMode") ?? "") ?? .disconnected }
        set { defaults.set(newValue.rawValue, forKey: "autoMode"); configure() }
    }
    var excluded: Set<String> {
        get { Set(defaults.stringArray(forKey: "ignoredKeyboards") ?? []) }
        set { defaults.set(newValue.sorted(), forKey: "ignoredKeyboards"); configure() }
    }

    init(keyboard: Keyboard, defaults: UserDefaults = .standard) {
        self.keyboard = keyboard
        self.defaults = defaults
        keyboard.onManualVisibility = { [weak self] in self?.manual() }
        keyboard.onDragStart = { [weak self] in self?.cancel() }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }

    private func cancel() {
        externalClick.cancel()
        revision += 1
        pending?.cancel()
        pending = nil
    }

    private func manual() {
        cancel()
        automatic = false
    }

    func configure() {
        cancel()
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        guard !suspended else { return }
        if mode != .off || keyboard.smartAvoidance {
            // Only a press that began outside the panel can trigger a focus check.
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
                guard let self, self.mode != .off || self.keyboard.panel.isVisible else { return }
                if event.type == .leftMouseDown {
                    self.cancel()
                    self.externalClick.mouseDown()
                    return
                }
                guard self.externalClick.mouseUp() else { return }
                let location = event.locationInWindow
                let fallback = CGPoint(x: location.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - location.y)
                self.clicked(event.cgEvent?.location ?? fallback)
            }
        }
        if automatic && mode == .off { keyboard.hide() }
        checkConnection()
    }

    // Re-query when clicked and while an auto-opened panel is visible, including after sleep.
    func checkConnection() {
        guard !suspended, automatic, mode == .disconnected, !checkingConnection else { return }
        checkingConnection = true
        let ticket = revision
        queue.async { [weak self] in
            let devices = HardwareKeyboard.devices()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.checkingConnection = false
                guard self.revision == ticket, self.automatic, let devices else { return }
                if devices.contains(where: { !self.excluded.contains($0.id) }) { self.keyboard.hide() }
            }
        }
    }

    private func clicked(_ point: CGPoint) {
        guard !keyboard.panel.isVisible || automatic || keyboard.smartAvoidance else { return }
        cancel()
        guard AXIsProcessTrusted() else { return }
        let ticket = revision
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.revision == ticket,
                  let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
                  pid != ProcessInfo.processInfo.processIdentifier else { return }
            let mode = self.mode
            let excluded = self.excluded
            let manual = self.keyboard.panel.isVisible && !self.automatic
            self.queue.async { [weak self] in
                var connected = false
                if !manual && mode == .disconnected {
                    guard let devices = HardwareKeyboard.devices() else { return }
                    connected = devices.contains { !excluded.contains($0.id) }
                }
                let result = connected ? nil : EditableTarget.at(point, pid: pid)
                let attached = connected
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.revision == ticket,
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
                    self.apply(mode: mode, connected: attached, editable: result?.editable, point: point, bounds: result?.bounds)
                }
            }
        }
        pending = work
        // Let the target app finish changing focus before asking it about the click.
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(115), execute: work)
    }

    private func appKitPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - point.y)
    }

    private func appKitFrame(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - rect.maxY,
               width: rect.width, height: rect.height)
    }

    func avoidCurrentFocus() {
        guard keyboard.smartAvoidance, keyboard.panel.isVisible, AXIsProcessTrusted(),
              let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier else { return }
        let ticket = revision
        queue.async { [weak self] in
            let focus = EditableTarget.focused(pid: pid)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.revision == ticket, self.keyboard.panel.isVisible,
                      self.keyboard.smartAvoidance, let screen = self.keyboard.panel.screen,
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
                self.keyboard.place(on: screen, avoiding: focus.map { self.appKitFrame($0.bounds) },
                                    click: focus?.caret.map(self.appKitPoint))
            }
        }
    }

    func apply(mode: AutoMode, connected: Bool, editable: Bool?, point: CGPoint, bounds: CGRect? = nil) {
        let location = appKitPoint(point)
        let target = bounds.map(appKitFrame)
        switch PopupPolicy.action(mode: mode, connected: connected, editable: editable,
                                  visible: keyboard.panel.isVisible, automatic: automatic) {
        case .show:
            automatic = true
            keyboard.showAutomatically(near: location, bounds: target)
        case .hide: keyboard.hide()
        case .none:
            guard keyboard.panel.isVisible, keyboard.smartAvoidance, let editable else { return }
            if automatic && editable {
                keyboard.showAutomatically(near: location, bounds: target)
            } else if let screen = keyboard.panel.screen {
                keyboard.place(on: screen, avoiding: editable ? target : nil, click: editable ? location : nil)
            }
        }
    }
}
