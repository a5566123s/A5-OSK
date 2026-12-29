import AppKit
import Carbon

enum TextToolsTests {
    static func run() {
        let suite = "local.a5osk.tests.text." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let board = NSPasteboard.withUniqueName()
        var accesses = 0
        let keys = Keyboard(defaults: defaults, pasteboard: { accesses += 1; return board })
        let library = keys.textLibrary
        let panel = keys.panel
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        keys.syncCandidates = false
        defer {
            keys.hide()
            board.releaseGlobally()
            defaults.removePersistentDomain(forName: suite)
        }
        let body = "第一行\n👨‍👩‍👧‍👦 hello 🌎 e\u{301} 你好\n第二行"
        let macro = TextMacro(name: "  回复  ", text: body)
        library.save(macro)
        library.save(TextMacro(name: " ", text: "skip"))
        library.save(TextMacro(name: "空", text: ""))
        precondition(library.macros.count == 1 && library.macros.first?.name == "回复")
        precondition(TextLibrary(defaults: defaults).macros == [macro])
        library.save(TextMacro(id: macro.id, name: "更新", text: body))
        precondition(library.macros.count == 1 && library.macros[0].name == "更新")
        library.delete(macro.id)
        precondition(TextLibrary(defaults: defaults).macros.isEmpty)
        library.save(macro)
        let chunks = TextInsertion.chunks(body)
        precondition(chunks.count > 1 && chunks.map { String(decoding: $0, as: UTF16.self) }.joined() == body)
        let swarm = "Swarm it!"
        precondition(TextInsertion.chunks(swarm) == [Array(swarm.utf16)])
        precondition(TextInsertion.prefersUnicode(role: "AXTextArea", chromium: true))
        precondition(TextInsertion.prefersUnicode(role: "AXTextField", chromium: true))
        precondition(TextInsertion.prefersUnicode(role: "AXSearchField", chromium: true))
        precondition(!TextInsertion.prefersUnicode(role: "AXTextArea", chromium: false))
        precondition(!TextInsertion.prefersUnicode(role: "AXSecureTextField", chromium: true))
        precondition(!TextInsertion.prefersUnicode(role: "AXGroup", chromium: true))
        precondition(!TextInsertion.prefersUnicode(role: "AXWebArea", chromium: true))
        library.poll()
        precondition(!library.historyEnabled && accesses == 0)
        var inserted = [String]()
        var strokes = [Stroke]()
        keys.onInsert = { inserted.append($0); return true }
        keys.onStroke = { strokes.append($0) }
        let view = panel.surface
        func tiles(_ parent: NSView) -> [Tile] { parent.subviews.compactMap { $0 as? Tile } }
        func child(_ parent: NSView, _ title: String) -> Tile {
            tiles(parent).first { $0.title == title || $0.accessibilityLabel() == title }!
        }
        func render(_ file: String) {
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/" + file + ".png"))
        }
        func check(_ parent: NSView) {
            let controls = tiles(parent)
            for (index, control) in controls.enumerated() {
                precondition(parent.bounds.contains(control.frame) && control.frame.width > 0)
                precondition(!controls.dropFirst(index + 1).contains { $0.frame.intersects(control.frame) })
            }
        }
        let area = NSRect(x: 0, y: 0, width: 1650, height: 940)
        keys.show()
        precondition(keys.splitPercent == 0 && keys.cursorPadEnabled && keys.symbolHoldEnabled)
        for w in [640, 920, 1200] {
            keys.width = CGFloat(w)
            for split in [14, 22, 30] {
                for fn in [false, true] {
                    keys.functions = fn
                    keys.shortcutsVisible = fn
                    keys.splitPercent = split
                    keys.layout(permission: true, screenFrame: area)
                    check(view)
                    let cut = view.splitCutout!
                    precondition(tiles(view).filter { $0.title == "空格" && $0.onCursorMove != nil }.count == 2)
                    precondition(!tiles(view).contains { $0.frame.intersects(cut) })
                    precondition(child(view, "t").frame.maxX < cut.minX && child(view, "y").frame.minX > cut.maxX)
                    if w == 920 && split == 22 && !fn { render("typing-split") }
                }
            }
        }
        keys.functions = false
        keys.shortcutsVisible = false
        keys.width = 920
        keys.splitPercent = 22
        keys.layout(permission: true)
        let space = child(view, "空格")
        func event(_ type: NSEvent.EventType, on tile: Tile, dx: CGFloat = 0, dy: CGFloat = 0) {
            let p = tile.convert(NSPoint(x: tile.bounds.midX + dx, y: tile.bounds.midY + dy), to: nil)
            let ev = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: 0,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            panel.sendEvent(ev)
        }
        event(.leftMouseDown, on: space)
        event(.leftMouseUp, on: space, dx: 2)
        event(.leftMouseDown, on: space)
        event(.leftMouseDragged, on: space, dx: 29)
        event(.leftMouseUp, on: space, dx: 29, dy: -23)
        child(view, "⇧").action?()
        event(.leftMouseDown, on: space)
        event(.leftMouseUp, on: space, dx: -15)
        precondition(strokes.map(\.code) == [49,124,124,126,123] && strokes.last!.flags.contains(.maskShift))
        precondition(space.title == "空格")
        let digit = child(view, "1")
        event(.leftMouseDown, on: digit)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.55))
        let picker = view.subviews.compactMap { $0 as? SymbolPicker }.first!
        render("typing-symbols")
        let bang = child(picker, "！")
        event(.leftMouseDragged, on: bang)
        event(.leftMouseUp, on: bang)
        precondition(inserted == ["！"] && strokes.count == 5 && picker.superview == nil)
        let second = child(view, "2")
        event(.leftMouseDown, on: second)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.55))
        event(.leftMouseUp, on: second)
        let secondPicker = view.subviews.compactMap { $0 as? SymbolPicker }.first!
        child(secondPicker, "@").action?()
        precondition(inserted == ["！", "@"] && secondPicker.superview == nil && strokes.count == 5)
        keys.cursorPadEnabled = false
        keys.symbolHoldEnabled = false
        keys.splitPercent = 0
        precondition(view.splitCutout == nil && child(view, "1").onHold == nil && child(view, "空格").onCursorMove == nil)
        keys.cursorPadEnabled = true
        keys.symbolHoldEnabled = true
        keys.setRecording(true)
        precondition(child(view, "1").onHold == nil && child(view, "空格").onCursorMove == nil)
        keys.setRecording(false)
        print("PASS: 18 split layouts, shift cursor selection, symbol drag and tap, recording isolation")

        child(view, "剪贴板").action?()
        func shelf() -> TextShelf { view.subviews.compactMap { $0 as? TextShelf }.first! }
        func reopenShelf() {
            let previous = shelf()
            child(previous, "关闭剪贴板面板").action?()
            precondition(previous.superview == nil)
            keys.openShelf()
        }
        precondition(child(shelf(), "文本宏").selected)
        child(shelf(), "剪贴板").action?()
        reopenShelf()
        precondition(child(shelf(), "剪贴板").selected)
        let restoredLibrary = TextLibrary(defaults: UserDefaults(suiteName: suite)!, pasteboard: { accesses += 1; return board })
        let restoredShelf = TextShelf(frame: shelf().frame, library: restoredLibrary)
        precondition(child(restoredShelf, "剪贴板").selected)
        library.poll()
        restoredLibrary.poll()
        precondition(!library.historyEnabled && !restoredLibrary.historyEnabled && accesses == 0)
        child(shelf(), "文本宏").action?()
        reopenShelf()
        precondition(child(shelf(), "文本宏").selected)
        print("PASS: shelf tab persistence with clipboard history disabled")
        check(shelf())
        render("typing-macros")
        child(shelf(), "回复").action?()
        precondition(inserted.last == body && !panel.isKeyWindow && accesses == 0)
        keys.openShelf()
        child(shelf(), "新建").action?()
        let editor = NSApp.windows.compactMap { $0 as? MacroEditor }.first { $0.isVisible }!
        editor.alphaValue = 0
        let controls = editor.contentView!.subviews
        let name = controls.compactMap { $0 as? NSTextField }.first { $0.isEditable }!
        let content = controls.compactMap { $0 as? NSScrollView }.first!.documentView as! NSTextView
        let buttons = controls.compactMap { $0 as? NSButton }
        name.stringValue = "临时"
        content.string = body
        buttons.first { $0.title == "保存" }!.performClick(nil)
        precondition(!editor.isVisible && library.macros.first?.name == "临时" && library.macros.first?.text == body)
        keys.openShelf()
        child(shelf(), "编辑文本宏").action?()
        precondition(editor.isVisible && name.stringValue == "临时" && content.string == body)
        let remove = buttons.first { $0.title == "删除" }!
        remove.performClick(nil)
        precondition(editor.isVisible && library.macros.count == 2)
        remove.performClick(nil)
        precondition(!editor.isVisible && library.macros == [macro])
        if IsSecureEventInputEnabled() || LockSession.locked != false {
            print("SKIP: isolated pasteboard requires an unlocked session without secure input")
            return
        }
        func copy(_ text: String) {
            board.clearContents()
            precondition(board.setString(text, forType: .string))
            library.poll()
        }
        copy("before")
        keys.openShelf()
        child(shelf(), "剪贴板").action?()
        child(shelf(), "开启剪贴板历史").action?()
        library.poll()
        precondition(library.historyEnabled && library.history.isEmpty)
        for marker in ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "public.file-url"] {
            board.clearContents()
            board.setString("skip", forType: .string)
            board.setString("marker", forType: .init(marker))
            library.poll()
            precondition(library.history.isEmpty)
        }
        copy(String(repeating: "x", count: TextLibrary.maxBytes + 1))
        precondition(library.history.isEmpty)
        for i in 0..<23 { copy("sample-\(i)") }
        copy("sample-4")
        precondition(library.history.count == 20 && library.history.first == "sample-4" && library.history.last == "sample-3")
        check(shelf())
        child(shelf(), "文本下一页").action?()
        child(shelf(), "文本上一页").action?()
        child(shelf(), "删除此条历史").action?()
        precondition(!library.history.contains("sample-4"))
        let historyShelf = shelf()
        child(historyShelf, "sample-22").action?()
        precondition(historyShelf.superview == nil)
        precondition(inserted.last == "sample-22" && board.string(forType: .string) == "sample-4")
        keys.openShelf()
        child(shelf(), "清空历史").action?()
        child(shelf(), "确认清空").action?()
        library.poll()
        precondition(library.history.isEmpty)
        copy("new")
        precondition(TextLibrary(defaults: defaults, pasteboard: { board }).history.isEmpty)
        library.historyEnabled = false
        let before = accesses
        copy("off")
        precondition(library.history.isEmpty && accesses == before && board.string(forType: .string) == "off")
        print("PASS: macro CRUD and insertion, isolated clipboard opt-in, filters, paging, retention, deletion and opt-out")
    }
}
