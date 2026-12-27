import AppKit

// A nonmodal editor lets the existing nonactivating keyboard type into this field.
final class ShortcutNameEditor: NSPanel, NSWindowDelegate {
    static let shared = ShortcutNameEditor()
    weak var keyboard: Keyboard?
    let field = NSTextField(frame: NSRect(x: 20, y: 76, width: 340, height: 28))
    private let caption = NSTextField(labelWithString: "")
    private let tip = NSTextField(labelWithString: "")
    private let showKeys = NSButton()
    override var canBecomeKey: Bool { true }
    private var commit: ((String) -> Void)?
    private var onClose: (() -> Void)?

    private init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 380, height: 162),
                   styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        delegate = self
        caption.frame = NSRect(x: 20, y: 117, width: 340, height: 22)
        caption.font = .systemFont(ofSize: 14, weight: .semibold)
        caption.lineBreakMode = .byTruncatingTail
        contentView?.addSubview(caption)
        field.usesSingleLineMode = true
        field.font = .systemFont(ofSize: 15)
        field.setAccessibilityLabel("显示名称")
        field.target = self
        field.action = #selector(save)
        contentView?.addSubview(field)
        tip.textColor = .secondaryLabelColor
        tip.font = .systemFont(ofSize: 12)
        tip.frame = NSRect(x: 20, y: 51, width: 340, height: 18)
        contentView?.addSubview(tip)
        func button(_ button: NSButton, _ text: String, _ x: CGFloat, _ action: Selector) {
            button.title = text
            button.bezelStyle = .rounded
            button.target = self
            button.action = action
            button.frame = NSRect(x: x, y: 11, width: 86, height: 32)
            self.contentView?.addSubview(button)
        }
        button(showKeys, "显示键盘", 14, #selector(openKeyboard))
        let cancel = NSButton()
        button(cancel, "取消", 192, #selector(cancelOperation(_:)))
        cancel.keyEquivalent = "\u{1b}"
        let saveButton = NSButton()
        button(saveButton, "保存", 280, #selector(save))
        saveButton.keyEquivalent = "\r"
    }

    func edit(item: Shortcut, library: ShortcutLibrary, adding: Bool = false,
              onClose: (() -> Void)? = nil, updated: @escaping () -> Void) {
        if isVisible { makeKeyAndOrderFront(nil); return }
        // The launcher menu can be used while a shortcut is still being picked.
        // Let the on-screen keys type into the field instead of capturing another key.
        if keyboard?.recording == true { keyboard?.setRecording(false) }
        let existing = adding && library.ordered.contains(item)
        title = adding ? "添加快捷键" : "重命名快捷键"
        tip.stringValue = adding ? "名称可选，留空保存将使用默认名称。" : "留空保存可恢复默认名称。"
        if existing {
            title = "快捷键已存在"
            tip.stringValue = "可以直接改名，保存后保留原位置。"
        }
        self.onClose = onClose
        let scope = library.scope == .vibe ? "Vibe Coding" : "主键盘"
        caption.stringValue = scope + "    ·    " + item.title
        field.placeholderString = library.defaultName(item)
        field.stringValue = library.name(item) ?? ""
        commit = { text in
            if adding && !existing { library.add(item) }
            library.rename(item, to: text)
            updated()
        }
        showKeys.isHidden = keyboard == nil || keyboard?.panel.isVisible == true
        positionEditor()
        makeKeyAndOrderFront(nil)
        makeFirstResponder(field)
        field.selectText(nil)
    }

    private func positionEditor() {
        guard let area = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame else { return }
        var rect = CGRect(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2,
                          width: frame.width, height: frame.height)
        if let keyboard, keyboard.panel.isVisible {
            rect = Placement.avoiding(keyboard.frame, preferred: rect, in: area)
        }
        setFrame(Placement.clamped(rect, in: area), display: false)
    }

    @objc private func openKeyboard() {
        keyboard?.show()
        showKeys.isHidden = true
        positionEditor()
        makeKeyAndOrderFront(nil)
        makeFirstResponder(field)
    }

    @objc func save() {
        let value = field.stringValue
        let apply = commit
        close()
        apply?(value)
    }

    override func cancelOperation(_ sender: Any?) { close() }

    func windowWillClose(_ notification: Notification) {
        commit = nil
        let finish = onClose
        onClose = nil
        finish?()
    }
}
