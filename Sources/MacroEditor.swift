import AppKit

// The keyboard stays nonactivating while the user composes a multiline macro.
final class MacroEditor: NSPanel, NSWindowDelegate {
    private let nameField = NSTextField()
    private let bodyField = NSTextView()
    private let note = NSTextField(labelWithString: "")
    private let remove = NSButton()
    private var editing: UUID?
    private var onSave: ((UUID) -> Void)?
    private weak var library: TextLibrary?
    private var confirming = false
    override var canBecomeKey: Bool { true }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 476, height: 284),
                   styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        delegate = self
        nameField.frame = NSRect(x: 18, y: 232, width: 440, height: 32)
        nameField.font = .systemFont(ofSize: 17)
        nameField.placeholderString = "名称，如「常用回复」"
        nameField.usesSingleLineMode = true
        nameField.setAccessibilityLabel("文本宏名称")
        contentView?.addSubview(nameField)
        let scroll = NSScrollView(frame: NSRect(x: 18, y: 90, width: 440, height: 132))
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        bodyField.frame = NSRect(origin: .zero, size: scroll.contentSize)
        bodyField.autoresizingMask = .width
        bodyField.isVerticallyResizable = true
        bodyField.textContainer?.widthTracksTextView = true
        bodyField.textContainerInset = NSSize(width: 5, height: 6)
        bodyField.isRichText = false
        bodyField.isAutomaticQuoteSubstitutionEnabled = false
        bodyField.isAutomaticDashSubstitutionEnabled = false
        bodyField.isAutomaticTextReplacementEnabled = false
        bodyField.font = .systemFont(ofSize: 16)
        bodyField.setAccessibilityLabel("文本宏内容")
        scroll.documentView = bodyField
        contentView?.addSubview(scroll)
        note.frame = NSRect(x: 18, y: 60, width: 440, height: 22)
        note.font = .systemFont(ofSize: 13)
        contentView?.addSubview(note)
        func add(_ button: NSButton, _ title: String, x: CGFloat, action: Selector) {
            button.title = title
            button.bezelStyle = .regularSquare
            button.font = .systemFont(ofSize: 16, weight: .medium)
            button.frame = NSRect(x: x, y: 12, width: 104, height: 42)
            button.target = self
            button.action = action
            contentView?.addSubview(button)
        }
        add(remove, "删除", x: 18, action: #selector(deleteMacro))
        remove.contentTintColor = .systemRed
        add(NSButton(), "取消", x: 240, action: #selector(cancelOperation(_:)))
        let saveButton = NSButton()
        add(saveButton, "保存", x: 354, action: #selector(save))
        saveButton.contentTintColor = .controlAccentColor
    }

    func edit(_ item: TextMacro?, keyboard: Keyboard, onSave: ((UUID) -> Void)? = nil) {
        if isVisible { makeKeyAndOrderFront(nil); return }
        self.onSave = onSave
        library = keyboard.textLibrary
        editing = item?.id
        title = item == nil ? "新建文本宏" : "编辑文本宏"
        nameField.stringValue = item?.name ?? ""
        bodyField.string = item?.text ?? ""
        note.stringValue = "支持多行纯文本，仅保存在本机。请勿保存密码等敏感信息。"
        note.textColor = .secondaryLabelColor
        confirming = false
        remove.isHidden = item == nil
        remove.title = "删除"
        let screen = keyboard.panel.isVisible ? keyboard.panel.screen :
            NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
        if let area = (screen ?? NSScreen.main)?.visibleFrame {
            let preferred = NSRect(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2,
                                   width: frame.width, height: frame.height)
            let target = keyboard.panel.isVisible ? Placement.avoiding(keyboard.frame, preferred: preferred, in: area) : preferred
            setFrame(Placement.clamped(target, in: area), display: false)
        }
        makeKeyAndOrderFront(nil)
        makeFirstResponder(nameField)
        nameField.selectText(nil)
    }

    @objc private func save() {
        let item = TextMacro(id: editing ?? UUID(), name: nameField.stringValue, text: bodyField.string)
        guard item.valid else {
            note.stringValue = "请填写名称（最多 32 字）和内容（最多 16 KB）。"
            note.textColor = .systemRed
            return
        }
        library?.save(item)
        let saved = onSave
        close()
        saved?(item.id)
    }

    @objc private func deleteMacro() {
        guard let editing else { return }
        guard confirming else { confirming = true; remove.title = "确认删除"; return }
        library?.delete(editing)
        close()
    }

    override func cancelOperation(_ sender: Any?) { close() }

    func windowWillClose(_ notification: Notification) {
        nameField.stringValue = ""
        bodyField.string = ""
        editing = nil
        onSave = nil
        library = nil
    }
}
