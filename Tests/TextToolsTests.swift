import AppKit
import Carbon

enum TextToolsTests {
    static func run() {
        do {
            let position = CGPoint(x: 120.25, y: 240.5)
            let target: pid_t = 123
            func mouseEvent(_ type: NSEvent.EventType, number: Int) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: position, modifierFlags: [], timestamp: 0,
                    windowNumber: 0, context: nil, eventNumber: number, clickCount: 1, pressure: 0)!
            }

            let release = mouseEvent(.leftMouseUp, number: 0)
            precondition(SplitPointerRefresh(split: false, event: release, position: position, target: target) == nil)
            let numberedRelease = mouseEvent(.leftMouseUp, number: 1)
            precondition(SplitPointerRefresh(split: true, event: numberedRelease, position: position, target: target) == nil)
            let press = mouseEvent(.leftMouseDown, number: 0)
            precondition(SplitPointerRefresh(split: true, event: press, position: position, target: target) == nil)

            let refresh = SplitPointerRefresh(split: true, event: release, position: position, target: target)!
            let moved = refresh.event(at: position, buttons: 0, frontmost: target, source: nil)
            precondition(moved?.type == .mouseMoved && moved?.location == position)
            let shifted = CGPoint(x: position.x + 1, y: position.y)
            precondition(refresh.event(at: shifted, buttons: 0, frontmost: target, source: nil) == nil)
            precondition(refresh.event(at: position, buttons: 1, frontmost: target, source: nil) == nil)
            precondition(refresh.event(at: position, buttons: 0, frontmost: target + 1, source: nil) == nil)
            precondition(refresh.event(at: position, buttons: 0, frontmost: nil, source: nil) == nil)
        }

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
        @discardableResult
        func render(_ file: String? = nil) -> NSBitmapImageRep {
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            if let file {
                try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/" + file + ".png"))
            }
            return bitmap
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
        func event(_ type: NSEvent.EventType, on tile: Tile, dx: CGFloat = 0, dy: CGFloat = 0, count: Int = 1) {
            let p = tile.convert(NSPoint(x: tile.bounds.midX + dx, y: tile.bounds.midY + dy), to: nil)
            let ev = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: 0,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: count, pressure: 1)!
            panel.sendEvent(ev)
        }

        do {
            precondition(keys.tabletSplit, "Tablet split must be enabled by default")
            let originalWidth = keys.width
            let originalWidthPercent = keys.screenWidthPercent
            defer {
                keys.functions = false
                keys.shortcutsVisible = false
                keys.width = originalWidth
                keys.screenWidthPercent = originalWidthPercent
                keys.splitPercent = 0
                strokes.removeAll()
            }

            let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
            let digits = "1234567890"
            func letterKeys() -> [Tile] {
                tiles(view).filter { !$0.isHidden && $0.title.count == 1 && alphabet.contains($0.title.uppercased()) }
            }
            func hands(_ row: [Tile], _ left: String, _ right: String) {
                let ordered = row.sorted { $0.frame.minX < $1.frame.minX }
                precondition(Set(ordered.map { $0.frame.minY }).count == 1)
                let leftKeys = ordered.filter { $0.frame.maxX <= view.bounds.midX }
                let rightKeys = ordered.filter { $0.frame.minX >= view.bounds.midX }
                precondition(leftKeys.map(\.title).joined() == left && rightKeys.map(\.title).joined() == right)
                precondition(ordered.count == leftKeys.count + rightKeys.count)
            }
            func tap(_ tile: Tile) {
                event(.leftMouseDown, on: tile)
                event(.leftMouseUp, on: tile)
            }
            func tapPage(_ title: String) {
                let tile = child(view, title)
                precondition(tile.title == title && !tile.isHidden)
                tap(tile)
            }

            for width in [640, 920, 1200, 100] {
                if width == 100 { keys.screenWidthPercent = width }
                else { keys.width = CGFloat(width) }
                for split in [14, 22, 30] {
                    for (fn, shortcuts) in [(false, false), (true, false), (false, true), (true, true)] {
                        keys.functions = fn
                        keys.shortcutsVisible = shortcuts
                        keys.splitPercent = split
                        keys.layout(permission: true)
                        let size = view.bounds.size
                        func checkPage() {
                            check(view)
                            precondition(view.bounds.size == size, "Tablet page switch resized the keyboard")
                            precondition(tiles(view).contains { $0.title == "F1" && !$0.isHidden } == fn)
                            precondition(tiles(view).contains { $0.accessibilityLabel() == "添加快捷键" && !$0.isHidden } == shortcuts)
                        }
                        checkPage()
                        let letters = letterKeys()
                        let q = child(view, "Q"), a = child(view, "A"), z = child(view, "Z")
                        precondition(q.frame.minY < a.frame.minY && a.frame.minY < z.frame.minY)
                        precondition(letters.map(\.title).sorted() == (alphabet + "GV").map(String.init).sorted())
                        precondition(letters.allSatisfy { $0.frame.width == q.frame.width })
                        let typing = letters + [child(view, "Shift"), child(view, "退格")]
                        hands(typing.filter { $0.frame.minY == q.frame.minY }, "QWERT", "YUIOP")
                        hands(typing.filter { $0.frame.minY == a.frame.minY }, "ASDFG", "GHJKL")
                        hands(typing.filter { $0.frame.minY == z.frame.minY }, "⇧ZXCV", "VBNM⌫")
                        let pitch = child(view, "W").frame.minX - q.frame.minX
                        precondition(abs(a.frame.minX - q.frame.minX - pitch / 2) <= 1)
                        precondition(abs(child(view, "P").frame.maxX - child(view, "L").frame.maxX - pitch / 2) <= 1)
                        for (title, code) in [("G", kVK_ANSI_G), ("V", kVK_ANSI_V)] {
                            let copies = letters.filter { $0.title == title }.sorted { $0.frame.minX < $1.frame.minX }
                            copies.forEach(tap)
                            precondition(strokes.map(\.code) == [UInt16(code), UInt16(code)])
                            strokes.removeAll()
                        }
                        let spaces = tiles(view).filter { $0.title == "空格" && !$0.isHidden }
                        hands(spaces, "空格", "空格")
                        precondition(spaces.count == 2 && spaces.allSatisfy { $0.onCursorMove != nil })

                        func titles() -> Set<String> { Set(tiles(view).filter { !$0.isHidden }.map(\.title)) }
                        let letterTitles = titles()
                        precondition(digits.allSatisfy { !letterTitles.contains(String($0)) })
                        tapPage("123")
                        checkPage()
                        precondition(letterKeys().isEmpty)
                        hands(tiles(view).filter { !$0.isHidden && $0.title.count == 1 && digits.contains($0.title) },
                              "12345", "67890")
                        let numberTitles = titles()
                        tapPage("符号")
                        checkPage()
                        precondition(letterKeys().isEmpty)
                        precondition(titles().subtracting(letterTitles.union(numberTitles)).contains { title in
                            !title.isEmpty && title.allSatisfy { $0.isPunctuation || $0.isSymbol }
                        })
                        tapPage("ABC")
                        checkPage()
                        precondition(titles() == letterTitles && strokes.isEmpty && inserted.isEmpty)
                    }
                }
            }
            keys.functions = false
            keys.shortcutsVisible = false
            keys.splitPercent = 30
            tap(child(view, "Shift"))
            tap(child(view, "Q"))
            tap(child(view, "P"))
            tapPage("123")
            tap(child(view, "9"))
            tap(child(view, "@"))
            tap(child(view, "。"))
            tapPage("符号")
            tap(child(view, "{"))
            tapPage("ABC")
            tap(child(view, "换行"))
            precondition(strokes == [
                Stroke(code: 12, flags: .maskShift), Stroke(code: 35), Stroke(code: 25),
                Stroke(code: 19, flags: .maskShift), Stroke(code: 33, flags: .maskShift), Stroke(code: 36)
            ] && inserted == ["。"])
            inserted.removeAll()
            keys.setRecording(true)
            precondition(tiles(view).contains { $0.title.hasPrefix("⌘") && !$0.isHidden && $0.style == .special })
            precondition(!tiles(view).contains { $0.title == "123" } && child(view, "q").onHold == nil)
            keys.setRecording(false)
            precondition(child(view, "123").title == "123")
            print("PASS: tablet split geometry, duplicate keys, symbols, recording and page transitions")
        }

        do {
            var selected = [String]()
            keys.selectInputSource = { selected.append($0); return true }
            keys.symbolHoldEnabled = false
            let methods = InputMethod.available
            precondition(!methods.isEmpty)
            for (split, tablet) in [(0, false), (22, false), (30, true)] {
                keys.tabletSplit = tablet
                keys.splitPercent = split
                keys.width = tablet ? 640 : 920
                keys.layout(permission: true)
                let globe = child(view, "切换中英文")
                var taps = 0
                globe.action = { taps += 1 }
                event(.leftMouseDown, on: globe)
                event(.leftMouseUp, on: globe)
                precondition(taps == 1)
                event(.leftMouseDown, on: globe)
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.55))
                guard let picker = view.subviews.compactMap({ $0 as? InputMethodPicker }).first else {
                    fatalError("Globe long press did not present the source list")
                }
                precondition(picker.bounds.contains(picker.bubble) && !picker.bubble.intersects(globe.frame))
                let active = picker.choices.first { $0.title.hasPrefix("✓") }!
                let expected = InputMethod.current!.id
                selected.removeAll()
                if tablet {
                    event(.leftMouseDragged, on: active)
                    event(.leftMouseUp, on: active)
                } else {
                    event(.leftMouseUp, on: globe)
                    precondition(picker.superview === view && selected.isEmpty)
                    event(.leftMouseDown, on: active)
                    event(.leftMouseUp, on: active)
                }
                precondition(taps == 1 && picker.superview == nil && selected == [expected] && !panel.isKeyWindow)
                precondition(globe.accessibilityPerformShowMenu())
                event(.leftMouseDown, on: globe)
                event(.leftMouseUp, on: globe)
                precondition(taps == 1 && selected == [expected] && !view.subviews.contains { $0 is InputMethodPicker })
                let many = (0..<37).map { InputMethodPicker.Option(id: String($0), name: "同名输入法") }
                let menu = InputMethodPicker()
                menu.present(over: globe, methods: many, current: "0") { selected.append($0) }
                selected.removeAll()
                for _ in 0..<37 {
                    precondition(menu.choices.allSatisfy { menu.bounds.contains($0.frame) })
                    for item in menu.choices.dropLast() { item.action?() }
                    if selected.count >= many.count { break }
                    menu.choices.last!.action?()
                }
                precondition(selected == many.map(\.id))
                menu.removeFromSuperview()
            }
            keys.setRecording(true)
            precondition(child(view, "切换中英文").onHold == nil)
            keys.setRecording(false)
            keys.splitPercent = 0
            keys.symbolHoldEnabled = true
            print("PASS: globe tap, independent hold, release, slide, dismissal, source IDs, paging, recording")
        }

        keys.tabletSplit = false
        let standardLabels = "1234567890abcdefghijklmnopqrstuvwxyz".map { String($0) }
        let clicks = Array("10qp29wo38ei47ru506ytyalskdjfhgmznx0cyvmbn1100").map(String.init)
        let codes = Dictionary(uniqueKeysWithValues: KeyLayout.rows.flatMap { $0 }
            .filter { standardLabels.contains($0.label) }.map { ($0.label, $0.code) })
        let expectedCodes = clicks.map { codes[$0]! }
        let typingKeyCounts = Dictionary(grouping: KeyLayout.rows.flatMap { $0 }, by: \.label).mapValues(\.count)
        precondition(typingKeyCounts["⇧"] == 2, "The typing layout must define two Shift keys")
        for w in [640, 920, 1200, 80, 100] {
            if w <= 100 { keys.screenWidthPercent = w }
            else { keys.width = CGFloat(w) }
            for split in [14, 22, 30] {
                for fn in [false, true] {
                    keys.functions = fn
                    keys.shortcutsVisible = fn
                    keys.splitPercent = split
                    keys.layout(permission: true, screenFrame: area)
                    check(view)
                    let layout = "width \(w), split \(split), Fn \(fn)"
                    let digit = child(view, "1")
                    let unitWidth = digit.frame.width
                    precondition(standardLabels.allSatisfy { child(view, $0).frame.width == unitWidth },
                                 "Standard key widths differ at \(layout)")
                    let controls = tiles(view)
                    let typingKeys = controls.filter {
                        !$0.isHidden && typingKeyCounts[$0.title] != nil
                            && [.normal, .special, .primary].contains($0.style)
                    }
                    let visibleKeyCounts = Dictionary(grouping: typingKeys, by: \.title).mapValues(\.count)
                    for (label, count) in typingKeyCounts {
                        precondition(visibleKeyCounts[label] == count, "Expected \(count) visible \(label) key(s) at \(layout)")
                    }

                    let leftEdge = typingKeys.map { $0.frame.minX }.min()!
                    let rightEdge = typingKeys.map { $0.frame.maxX }.max()!
                    let pitch = child(view, "2").frame.minX - digit.frame.minX
                    for group in ["qwert", "asdfg", "zxcvb"] {
                        for (column, label) in group.enumerated() {
                            let frame = child(view, String(label)).frame
                            precondition(frame.minX == leftEdge + CGFloat(column) * pitch,
                                         "\(label) is out of its left-hand column at \(layout)")
                        }
                    }
                    for group in ["yuiop", "hjkl;", "nm,./"] {
                        for (column, label) in group.enumerated() {
                            let frame = child(view, String(label)).frame
                            let offset = CGFloat(group.count - 1 - column) * pitch
                            precondition(frame.maxX == rightEdge - offset && frame.width == unitWidth,
                                         "\(label) is out of its right-hand column at \(layout)")
                        }
                    }
                    for label in ["⇥", "⇪"] {
                        precondition(abs(child(view, label).frame.width - unitWidth) <= 1,
                                     "\(label) width differs from the letter keys by more than 1 pt at \(layout)")
                    }

                    let spaces = controls.filter { $0.title == "空格" }.sorted { $0.frame.minX < $1.frame.minX }
                    precondition(spaces.count == 2 && spaces.allSatisfy { $0.onCursorMove != nil }, layout)
                    precondition(spaces[0].frame.width == spaces[1].frame.width, "Space widths differ at \(layout)")
                    precondition(spaces[0].frame.minX == leftEdge && spaces[1].frame.maxX == rightEdge,
                                 "Spacebars must stay within thumb reach at \(layout)")

                    let bounds = view.bounds
                    let gapWidth = (bounds.width * CGFloat(split) / 100).rounded()
                    let gap = NSRect(x: bounds.midX - gapWidth / 2, y: digit.frame.minY,
                                     width: gapWidth, height: spaces.map { $0.frame.maxY }.max()! - digit.frame.minY)
                    precondition(child(view, "t").frame.maxX <= gap.minX && child(view, "y").frame.minX >= gap.maxX,
                                 "t and y must straddle the gap at \(layout)")
                    precondition(spaces[0].frame.maxX <= gap.minX && spaces[1].frame.minX >= gap.maxX,
                                 "Space keys must straddle the gap at \(layout)")
                    precondition(!controls.contains { $0.frame.intersects(gap) }, "Key overlaps the gap at \(layout)")
                    let bitmap = render(w == 920 && split == 22 && !fn ? "typing-split" : nil)
                    let center = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)
                    precondition(center?.alphaComponent == 1, "Bitmap center must be opaque at \(layout)")

                    // Remote taps can share a multi-click sequence even across opposite hands.
                    for multi in [false, true] {
                        for (index, title) in clicks.enumerated() {
                            let tile = child(view, title)
                            let count = multi ? index % 4 + 1 : 1
                            event(.leftMouseDown, on: tile, count: count)
                            event(.leftMouseUp, on: tile, count: count)
                        }
                        precondition(strokes.map(\.code) == expectedCodes, "Wrong key at \(layout), multi=\(multi)")
                        strokes.removeAll()
                    }
                }
            }
        }
        keys.functions = false
        keys.shortcutsVisible = false
        keys.width = 920
        keys.splitPercent = 22
        keys.layout(permission: true)
        let space = child(view, "空格")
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
        precondition(tiles(view).filter { $0.title == "空格" }.count == 1
                     && child(view, "1").onHold == nil && child(view, "空格").onCursorMove == nil)
        let tabFrame = child(view, "⇥").frame
        let qFrame = child(view, "q").frame
        precondition(tabFrame.minY == qFrame.minY && tabFrame.maxX <= qFrame.minX,
                     "Tab must be to the left of Q after restoring the joined layout")
        keys.cursorPadEnabled = true
        keys.symbolHoldEnabled = true
        keys.setRecording(true)
        precondition(child(view, "1").onHold == nil && child(view, "空格").onCursorMove == nil)
        keys.setRecording(false)
        print("PASS: 30 split layouts, cross-key multi-clicks, shift cursor selection, symbol drag and tap, recording isolation")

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
