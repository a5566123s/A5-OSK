import AppKit

enum SplitCenterTests {
    static func run() {
        let suite = "local.a5osk.tests.center." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let keys = Keyboard(defaults: defaults)
        keys.syncCandidates = false
        keys.highlights.enabled = false
        let panel = keys.panel
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        defer {
            keys.hide()
            defaults.removePersistentDomain(forName: suite)
        }
        let launcher = LauncherPanel(defaults: defaults)
        let bar = launcher.pill.bar
        keys.vibeBar = bar
        bar.bindMacros(to: keys)
        var sent: [Stroke] = []
        var inserted: [String] = []
        keys.onStroke = { sent.append($0) }
        keys.onInsert = { inserted.append($0); return true }
        defaults.set("unknown", forKey: "splitCenterMode")
        precondition(keys.splitMode == .pointer)
        keys.show()
        precondition(keys.center == nil)
        let surface = panel.surface
        func tiles(_ v: NSView) -> [Tile] { v.subviews.compactMap { $0 as? Tile } }
        func center() -> SplitCenter { keys.center! }
        func find(_ label: String) -> Tile {
            guard let result = tiles(center()).first(where: { $0.accessibilityLabel() == label || $0.title == label })
            else { fatalError("Missing center control: " + label) }
            return result
        }
        func event(_ view: NSView, _ kind: NSEvent.EventType, dx: CGFloat = 0, dy: CGFloat = 0, time: Double = 0) {
            let position = view.convert(NSPoint(x: view.bounds.midX + dx, y: view.bounds.midY + dy), to: nil)
            let e = NSEvent.mouseEvent(with: kind, location: position, modifierFlags: [], timestamp: time,
                                      windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            panel.sendEvent(e)
        }
        func tap(_ view: NSView) {
            event(view, .leftMouseDown)
            event(view, .leftMouseUp)
        }
        let screen = NSRect(x: 0, y: 0, width: 1874, height: 1056)
        for tablet in [true, false] {
            keys.tabletSplit = tablet
            for percent in [14, 22, 30] {
                keys.splitPercent = percent
                for width in [640, 920, 1200, 100] {
                    if width == 100 { keys.screenWidthPercent = width }
                    else { keys.width = CGFloat(width) }
                    keys.layout(centered: true, permission: true, screenFrame: screen)
                    for mode in SplitMode.allCases {
                        keys.splitMode = mode
                        let c = center()
                        precondition(c.mode == mode && SplitMode.load(UserDefaults(suiteName: suite)!) == mode)
                        precondition(surface.bounds.contains(c.frame))
                        precondition(!tiles(surface).contains { $0.frame.intersects(c.frame) })
                        for (i, view) in c.subviews.enumerated() {
                            precondition(view.frame.width > 0 && view.frame.height > 0 && c.bounds.contains(view.frame))
                            precondition(!c.subviews.dropFirst(i + 1).contains { $0.frame.intersects(view.frame) })
                        }
                        if mode == .blank {
                            let restore = find("显示工具")
                            precondition(c.subviews.count == 1 && restore.frame.height >= 44)
                            precondition(restore.frame.contains(NSPoint(x: c.bounds.midX, y: c.bounds.midY)))
                            tap(restore)
                            precondition(keys.splitMode == .vibe && sent.isEmpty && inserted.isEmpty)
                            keys.splitMode = .blank
                        }
                    }
                    // Tapping beside the restore button still offers all modes.
                    let side = -center().bounds.midY + 6
                    event(center(), .leftMouseDown, dy: side)
                    event(center(), .leftMouseUp, dy: side)
                    tap(find("数字键盘"))
                    precondition(keys.splitMode == .numbers)
                    if tablet {
                        tap(tiles(surface).first { $0.title == "123" }!)
                        precondition(!tiles(surface).contains { $0.frame.intersects(center().frame) })
                        tap(tiles(surface).first { $0.title == "ABC" }!)
                    }
                }
            }
        }
        keys.tabletSplit = true
        keys.splitPercent = 30
        keys.width = 1200
        keys.layout(centered: true, permission: true)
        precondition(tiles(center()).count == 17)
        for digit in ["1","9","2","8","0","0","-","."] { tap(find(digit)) }
        precondition(sent.map(\.code) == [18,25,19,28,29,29,27,47])
        sent.removeAll()
        tap(find("光标编辑"))
        func pad() -> SplitPad { center().subviews.compactMap { $0 as? SplitPad }.first! }
        tap(find("选择"))
        event(pad(), .leftMouseDown)
        event(pad(), .leftMouseDragged, dx: 30)
        event(pad(), .leftMouseUp, dx: 30)
        precondition(sent == Array(repeating: Shortcut(124, .maskShift).stroke, count: 2))
        for command in ["复制","粘贴","撤销","重做"] { tap(find(command)) }
        precondition(sent.suffix(4) == [Shortcut(8).stroke, Shortcut(9).stroke, Shortcut(6).stroke, Shortcut(6,[.maskShift,.maskCommand]).stroke])
        event(pad(), .leftMouseDown, dy: -pad().bounds.height * 0.4)
        event(pad(), .leftMouseUp, dy: -pad().bounds.height * 0.4)
        precondition(sent.last == Shortcut(126, []).stroke)
        tap(find("触控板"))
        var actions: [PointerAction] = []
        let pointer = pad()
        pointer.allowed = { true }
        pointer.post = { actions.append($0) }
        event(pointer, .leftMouseDown)
        event(pointer, .leftMouseDragged, dx: 12)
        event(pointer, .leftMouseUp, dx: 12)
        tap(pointer)
        event(pointer, .leftMouseDown)
        event(pointer, .leftMouseUp, time: 0.6)
        tap(find("左键"))
        tap(find("右键"))
        let rail = pointer.bounds.midX - 5
        event(pointer, .leftMouseDown, dx: rail)
        event(pointer, .leftMouseUp, dx: rail, dy: 12)
        precondition(actions.map(\.kind) == [.move, .left, .right, .left, .right, .scroll(-48)])
        precondition(actions.allSatisfy { $0.target == actions.first?.target })
        let events = actions.flatMap { $0.events(screenTop: 1100, source: nil) }
        precondition(events.map(\.type) == [.mouseMoved, .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
                                           .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .scrollWheel])
        precondition(events.allSatisfy { $0.location.y == 1100 - actions[0].target.y })
        pointer.allowed = { false }
        tap(pointer)
        precondition(actions.count == 6)
        tap(find("Vibe Coding"))
        sent.removeAll()
        for title in ["中断","换行","运行"] { tap(find(title)) }
        precondition(sent == [Shortcut(8,.maskControl).stroke, Shortcut(36,.maskShift).stroke, Shortcut(36,[]).stroke])
        let macro = TextMacro(name: "测试宏", text: "Sample text")
        keys.textLibrary.save(macro)
        tap(find("＋"))
        let picker = bar.picker!
        picker.choose(picker.groups[.macros]!.first { $0.title == macro.name }!)
        tap(find(macro.name))
        precondition(inserted == [macro.text] && bar.picker == nil)
        keys.textLibrary.delete(macro.id)
        precondition(!tiles(center()).contains { $0.title == macro.name })
        for mode in SplitMode.allCases where mode != .blank {
            keys.splitMode = mode
            tap(find("留白"))
            keys.splitMode = .blank
            keys.hide()
            keys.show()
            precondition(keys.splitMode == .blank && center().subviews.count == 1)
            precondition(SplitMode.lastActive(UserDefaults(suiteName: suite)!) == mode)
            tap(find("显示工具"))
            precondition(keys.splitMode == mode && center().mode == mode)
        }
        for invalid in [nil, "blank", "unknown"] as [String?] {
            defaults.set(invalid, forKey: "splitCenterLastActive")
            precondition(SplitMode.lastActive(defaults) == .pointer)
        }
        keys.splitPercent = 0
        precondition(keys.center == nil)
        print("PASS: split center, both layouts, 3 gaps, 4 sizes, five modes, gestures, pointer events, macros and persistence")
    }
}
